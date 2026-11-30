import Foundation
import SwiftUI

final class Repackager: ObservableObject {

    // MARK: - Published state

    @Published var dmgURL: URL?
    @Published var orgInfoURL: URL?
    @Published var modules: [CiscoModule] = []
    @Published var disableVPN = false
    @Published var disableCEF = false
    @Published var logText = ""
    @Published var busy = false
    @Published var analyzed = false
    @Published var ciscoVersion = ""
    @Published var volumeName = ""
    @Published var packageIdentifier = "com.ciscorepackager.secureclient"
    @Published var lastBuiltPackage: URL?

    var selectedCount: Int { modules.filter { $0.enabled }.count }
    var canBuild: Bool { analyzed && !busy && stagedPkgURL != nil && selectedCount > 0 }

    // MARK: - Internals

    /// Staging directory inside the app's own temporary folder.
    private let workRoot: URL = {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CiscoRepackager", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()

    /// Local copy of "Cisco Secure Client.pkg" extracted from the DMG.
    private var stagedPkgURL: URL?

    /// Path inside the built package where everything is staged at install time.
    private let installStagePath = "/private/tmp/ciscorepackager"

    // MARK: - Logging

    private func log(_ line: String) {
        DispatchQueue.main.async {
            self.logText += line + "\n"
        }
    }

    private func set(_ block: @escaping () -> Void) {
        DispatchQueue.main.async(execute: block)
    }

    // MARK: - Reset

    func reset() {
        guard !busy else { return }
        dmgURL = nil
        orgInfoURL = nil
        modules = []
        disableVPN = false
        disableCEF = false
        logText = ""
        analyzed = false
        ciscoVersion = ""
        volumeName = ""
        lastBuiltPackage = nil
        stagedPkgURL = nil
        try? FileManager.default.removeItem(at: workRoot)
        try? FileManager.default.createDirectory(at: workRoot, withIntermediateDirectories: true)
    }

    func setDMG(_ url: URL) {
        guard !busy else { return }
        dmgURL = url
        modules = []
        analyzed = false
        ciscoVersion = ""
        volumeName = ""
        stagedPkgURL = nil
        lastBuiltPackage = nil
        logText = ""
    }

    // MARK: - Analyze

    func analyze() {
        guard let dmg = dmgURL, !busy else { return }
        busy = true
        logText = ""
        log("Analyzing \(dmg.lastPathComponent)…")

        DispatchQueue.global(qos: .userInitiated).async {
            var mountPoint: URL?
            do {
                let mp = try self.mount(dmg: dmg)
                mountPoint = mp
                let volume = mp.lastPathComponent
                self.log("Mounted volume: \(volume)")

                let pkg = try self.findPackage(on: mp)
                self.log("Package: \(pkg.lastPathComponent)")

                let version = self.detectVersion(volumeName: volume, dmgName: dmg.lastPathComponent)
                self.log("Cisco version: \(version.isEmpty ? "unknown" : version)")

                let choices = try self.readChoices(pkg: pkg)
                self.log("Detected \(choices.count) selectable modules.")

                // Cache the pkg locally so the DMG can be unmounted right away.
                let cached = self.workRoot.appendingPathComponent("Cisco Secure Client.pkg")
                try? FileManager.default.removeItem(at: cached)
                self.log("Copying package to local staging area…")
                try FileManager.default.copyItem(at: pkg, to: cached)

                self.set {
                    self.volumeName = volume
                    self.ciscoVersion = version
                    self.modules = choices
                    self.stagedPkgURL = cached
                    self.analyzed = true
                    self.busy = false
                }
                self.log("Ready to build.")
            } catch {
                self.log("ERROR: \(error.localizedDescription)")
                self.set { self.busy = false }
            }
            if let mp = mountPoint { self.detach(mp) }
        }
    }

    private func mount(dmg: URL) throws -> URL {
        let r = try Shell.run("/usr/bin/hdiutil",
                              ["attach", dmg.path, "-nobrowse", "-readonly", "-noverify", "-plist"])
        guard r.ok, let data = r.stdout.data(using: .utf8) else {
            throw RepackError.message("hdiutil attach failed. \(r.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            throw RepackError.message("Unable to read hdiutil output.")
        }
        for entity in entities {
            if let mp = entity["mount-point"] as? String, !mp.isEmpty {
                return URL(fileURLWithPath: mp)
            }
        }
        throw RepackError.message("The DMG mounted but no volume was found.")
    }

    private func detach(_ mountPoint: URL) {
        _ = try? Shell.run("/usr/bin/hdiutil", ["detach", mountPoint.path, "-quiet"])
        log("Unmounted \(mountPoint.lastPathComponent).")
    }

    private func findPackage(on volume: URL) throws -> URL {
        let items = (try? FileManager.default.contentsOfDirectory(at: volume,
                                                                 includingPropertiesForKeys: nil)) ?? []
        let pkgs = items.filter { $0.pathExtension.lowercased() == "pkg" }
        // Prefer the main "Cisco Secure Client.pkg" over any module-specific package.
        if let main = pkgs.first(where: { $0.lastPathComponent.lowercased().contains("secure client") })
            ?? pkgs.first(where: { $0.lastPathComponent.lowercased().contains("anyconnect") }) {
            return main
        }
        if let only = pkgs.first, pkgs.count == 1 { return only }
        throw RepackError.message("No Cisco Secure Client .pkg found on the mounted volume. Make sure this is the predeploy DMG.")
    }

    private func detectVersion(volumeName: String, dmgName: String) -> String {
        let pattern = "[0-9]+\\.[0-9]+\\.[0-9]+(\\.[0-9]+)?"
        for candidate in [volumeName, dmgName] {
            if let range = candidate.range(of: pattern, options: .regularExpression) {
                return String(candidate[range])
            }
        }
        return ""
    }

    // MARK: - Choice discovery

    /// Module discovery is deliberately **offline**: it only ever reads the manifest
    /// embedded in the package. Nothing about the Mac running this app — installed
    /// receipts, existing Cisco modules, macOS version — influences the result, so the
    /// same DMG always yields the same module list on any machine.
    private func readChoices(pkg: URL) throws -> [CiscoModule] {
        // 1. Fast path: pull just the Distribution file out of the flat package.
        if let xml = try? distributionViaXar(pkg: pkg) {
            let modules = parseDistribution(xml)
            if !modules.isEmpty {
                log("Module list read from the package Distribution manifest (offline).")
                return modules
            }
        }

        // 2. Same manifest, obtained by expanding the package instead.
        if let xml = try? distributionViaPkgutil(pkg: pkg) {
            let modules = parseDistribution(xml)
            if !modules.isEmpty {
                log("Module list read from the expanded package manifest (offline).")
                return modules
            }
        }

        throw RepackError.message(
            "Could not read the Distribution manifest from this package. "
            + "It may not be a Cisco Secure Client predeploy DMG.")
    }

    /// Extracts only the Distribution file — no payload is decompressed.
    private func distributionViaXar(pkg: URL) throws -> String {
        let dir = workRoot.appendingPathComponent("dist-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let r = try Shell.run("/usr/bin/xar", ["-x", "-f", pkg.path, "Distribution", "-C", dir.path])
        guard r.ok else {
            throw RepackError.message("xar could not extract the Distribution file.")
        }
        return try String(contentsOf: dir.appendingPathComponent("Distribution"), encoding: .utf8)
    }

    /// Fallback that stays offline: expand the package and read the same manifest.
    private func distributionViaPkgutil(pkg: URL) throws -> String {
        let dir = workRoot.appendingPathComponent("expand-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)          // pkgutil requires a fresh path
        defer { try? FileManager.default.removeItem(at: dir) }

        let r = try Shell.run("/usr/sbin/pkgutil", ["--expand", pkg.path, dir.path])
        guard r.ok else {
            throw RepackError.message("pkgutil could not expand the package.")
        }
        return try String(contentsOf: dir.appendingPathComponent("Distribution"), encoding: .utf8)
    }

    private func parseDistribution(_ xml: String) -> [CiscoModule] {
        // Order comes from <choices-outline>, which is exactly Cisco's own UI order.
        var ordered: [String] = []
        if let outline = Self.slice(xml, from: "<choices-outline", to: "</choices-outline>") {
            for groups in Self.matches(in: outline, pattern: "choice=\"([^\"]+)\"") {
                let identifier = groups.count > 1 ? groups[1] : ""
                if !identifier.isEmpty && !ordered.contains(identifier) {
                    ordered.append(identifier)
                }
            }
        }
        guard !ordered.isEmpty else { return [] }

        // Attributes of every <choice …> element.
        var attributes: [String: [String: String]] = [:]
        for groups in Self.matches(in: xml, pattern: "<choice\\s[^>]*>") {
            let tag = groups.isEmpty ? "" : groups[0]
            let attrs = Self.attributes(in: tag)
            if let identifier = attrs["id"] { attributes[identifier] = attrs }
        }

        var result: [CiscoModule] = []
        var hidden: [String] = []
        for identifier in ordered {
            if identifier.isEmpty || identifier == "customize" { continue }
            let attrs = attributes[identifier] ?? [:]
            if attrs["start_visible"] == "false" {
                hidden.append(identifier)
                continue
            }
            let locked = attrs["start_enabled"] == "false"
            result.append(ModuleCatalog.module(for: identifier, required: locked))
        }

        if !hidden.isEmpty {
            log("Hidden choices skipped: \(hidden.joined(separator: ", "))")
        }
        let required = result.filter { $0.required }.map { $0.id }
        if !required.isEmpty {
            log("Required by the package: \(required.joined(separator: ", "))")
        }
        return result
    }

    // MARK: - Tiny text helpers

    private static func slice(_ text: String, from: String, to: String) -> String? {
        guard let a = text.range(of: from), let b = text.range(of: to, range: a.upperBound..<text.endIndex) else {
            return nil
        }
        return String(text[a.upperBound..<b.lowerBound])
    }

    /// Returns, for each match, the full match at index 0 followed by its capture groups.
    private static func matches(in text: String, pattern: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let ns = text as NSString
        let all = regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        return all.map { match in
            (0..<match.numberOfRanges).map { index in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
        }
    }

    private static func attributes(in tag: String) -> [String: String] {
        var result: [String: String] = [:]
        for groups in matches(in: tag, pattern: "([A-Za-z_][A-Za-z0-9_:-]*)=\"([^\"]*)\"") where groups.count > 2 {
            result[groups[1]] = groups[2]
        }
        return result
    }

    // MARK: - Build

    var suggestedFileName: String {
        let version = ciscoVersion.isEmpty ? "unknown" : ciscoVersion
        return "CiscoSecureClient-\(version)-Jamf.pkg"
    }

    func build(to destination: URL) {
        guard let sourcePkg = stagedPkgURL, !busy else { return }
        busy = true
        let version = ciscoVersion.isEmpty ? "1.0" : ciscoVersion
        let selected = modules
        let identifier = packageIdentifier.isEmpty ? "com.ciscorepackager.secureclient" : packageIdentifier
        let orgInfo = orgInfoURL
        let noVPN = disableVPN
        let noCEF = disableCEF

        log("")
        log("Building Jamf package…")

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let fm = FileManager.default
                let build = self.workRoot.appendingPathComponent("build-\(UUID().uuidString)", isDirectory: true)
                let payloadRoot = build.appendingPathComponent("payload", isDirectory: true)
                let stage = payloadRoot.appendingPathComponent("private/tmp/ciscorepackager", isDirectory: true)
                let scripts = build.appendingPathComponent("scripts", isDirectory: true)
                try fm.createDirectory(at: stage, withIntermediateDirectories: true)
                try fm.createDirectory(at: scripts, withIntermediateDirectories: true)

                // 1. Cisco package payload
                try fm.copyItem(at: sourcePkg, to: stage.appendingPathComponent("Cisco Secure Client.pkg"))
                self.log("• Staged Cisco Secure Client.pkg")

                // 2. choices.xml
                let choiceData = try self.choiceChangesData(for: selected)
                try choiceData.write(to: stage.appendingPathComponent("choices.xml"))
                let on = selected.filter { $0.enabled }.map { $0.id }.joined(separator: ", ")
                self.log("• choices.xml written — enabled: \(on)")

                // 3. ACTransforms.xml (optional)
                if noVPN || noCEF {
                    var xml = "<ACTransforms>\n"
                    if noVPN { xml += "    <DisableVPN>true</DisableVPN>\n" }
                    if noCEF { xml += "    <DisableCustomerExperienceFeedback>true</DisableCustomerExperienceFeedback>\n" }
                    xml += "</ACTransforms>\n"
                    try xml.write(to: stage.appendingPathComponent("ACTransforms.xml"),
                                  atomically: true, encoding: .utf8)
                    self.log("• ACTransforms.xml written (DisableVPN=\(noVPN), DisableCEF=\(noCEF))")
                }

                // 4. OrgInfo.json (optional) — validated before shipping
                if let orgInfo {
                    self.validateOrgInfo(at: orgInfo)
                    try fm.copyItem(at: orgInfo, to: stage.appendingPathComponent("OrgInfo.json"))
                    self.log("• OrgInfo.json included")
                }

                // 5. postinstall
                let script = self.postinstallScript(includeOrgInfo: orgInfo != nil)
                let scriptURL = scripts.appendingPathComponent("postinstall")
                try script.write(to: scriptURL, atomically: true, encoding: .utf8)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
                self.log("• postinstall script generated")

                // 6. pkgbuild
                try? fm.removeItem(at: destination)
                let args = ["--root", payloadRoot.path,
                            "--scripts", scripts.path,
                            "--identifier", identifier,
                            "--version", version,
                            "--install-location", "/",
                            "--ownership", "recommended",
                            destination.path]
                self.log("• Running pkgbuild…")
                let r = try Shell.run("/usr/bin/pkgbuild", args)
                guard r.ok else {
                    throw RepackError.message("pkgbuild failed (\(r.status)). \(r.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
                }

                try? fm.removeItem(at: build)

                let attributes = try? fm.attributesOfItem(atPath: destination.path)
                let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
                let mb = Double(size) / 1_048_576.0
                self.log("")
                self.log("✅ Built \(destination.lastPathComponent) (\(String(format: "%.1f", mb)) MB)")
                self.log("Package identifier: \(identifier)   Version: \(version)")
                self.log("Upload to Jamf Pro and deploy with a policy — no After script required.")

                self.set {
                    self.lastBuiltPackage = destination
                    self.busy = false
                }
            } catch {
                self.log("ERROR: \(error.localizedDescription)")
                self.set { self.busy = false }
            }
        }
    }

    /// `installer -applyChoiceChangesXML` expects an array of choice-change dictionaries.
    private func choiceChangesData(for modules: [CiscoModule]) throws -> Data {
        let array: [[String: Any]] = modules.map { module in
            [
                "choiceIdentifier": module.id,
                "choiceAttribute": "selected",
                "attributeSetting": module.enabled ? 1 : 0
            ]
        }
        return try PropertyListSerialization.data(fromPropertyList: array, format: .xml, options: 0)
    }

    /// Catches the usual OrgInfo.json mistakes before they reach a fleet of Macs.
    private func validateOrgInfo(at url: URL) {
        guard let data = try? Data(contentsOf: url) else {
            log("WARNING: OrgInfo.json could not be read.")
            return
        }
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            log("WARNING: OrgInfo.json is not valid JSON — Umbrella will report a missing profile.")
            return
        }
        let expected = ["organizationId", "fingerprint", "userId"]
        let missing = expected.filter { json[$0] == nil }
        if missing.isEmpty {
            let org = json["organizationId"].map { "\($0)" } ?? "?"
            log("• OrgInfo.json validated — organizationId \(org)")
        } else {
            log("WARNING: OrgInfo.json is missing \(missing.joined(separator: ", ")).")
        }
    }

    private func postinstallScript(includeOrgInfo: Bool) -> String {
        var s = """
        #!/bin/bash
        # ---------------------------------------------------------------
        # Generated by CiscoRepackager
        # Installs Cisco Secure Client silently with a fixed module set.
        # ---------------------------------------------------------------
        STAGE="\(installStagePath)"
        PKG="$STAGE/Cisco Secure Client.pkg"
        CHOICES="$STAGE/choices.xml"
        LOG="/var/log/ciscorepackager.log"

        exec >> "$LOG" 2>&1
        echo "=== $(date '+%Y-%m-%d %H:%M:%S') CiscoRepackager postinstall ==="

        if [ ! -e "$PKG" ]; then
            echo "ERROR: staged package missing at $PKG"
            exit 1
        fi

        # ACTransforms.xml and OrgInfo.json must sit next to the package at install time.
        cd "$STAGE" || exit 1

        /usr/sbin/installer -pkg "$PKG" -applyChoiceChangesXML "$CHOICES" -target /
        RC=$?
        echo "installer exit code: $RC"

        """

        if includeOrgInfo {
            s += """

            # -----------------------------------------------------------------
            # Umbrella organisation profile.
            # The directory is created if the installer has not made it yet, and
            # the agent is restarted so it actually reads the new profile.
            # -----------------------------------------------------------------
            if [ -f "$STAGE/OrgInfo.json" ]; then
                DEPLOYED=0
                for DIR in /opt/cisco/secureclient/Umbrella /opt/cisco/anyconnect/Umbrella; do
                    PARENT=$(/usr/bin/dirname "$DIR")
                    [ -d "$PARENT" ] || continue
                    /bin/mkdir -p "$DIR"
                    /bin/cp "$STAGE/OrgInfo.json" "$DIR/OrgInfo.json"
                    /usr/sbin/chown root:wheel "$DIR/OrgInfo.json"
                    /bin/chmod 644 "$DIR/OrgInfo.json"
                    echo "OrgInfo.json deployed to $DIR"
                    DEPLOYED=1
                done

                if [ "$DEPLOYED" -eq 0 ]; then
                    echo "WARNING: no Cisco directory found - OrgInfo.json was NOT deployed."
                else
                    for NAME in $(/bin/ls /Library/LaunchDaemons 2>/dev/null | /usr/bin/grep -i umbrella); do
                        PL="/Library/LaunchDaemons/$NAME"
                        LABEL=$(/usr/libexec/PlistBuddy -c "Print :Label" "$PL" 2>/dev/null)
                        if [ -n "$LABEL" ]; then
                            if /bin/launchctl kickstart -k "system/$LABEL" 2>/dev/null; then
                                echo "Restarted $LABEL"
                            else
                                echo "Could not restart $LABEL (starts on next login)"
                            fi
                        fi
                    done
                fi
            fi

            """
        }

        s += """

        /bin/rm -rf "$STAGE"
        echo "Staging area removed."
        exit $RC
        """
        return s
    }
}
