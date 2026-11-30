import SwiftUI
import UniformTypeIdentifiers
import AppKit

// MARK: - Root

struct ContentView: View {
    @EnvironmentObject var engine: Repackager

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar()
            StepRail()
            Divider().overlay(Theme.hairline)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    SourceSection()
                    ModulesSection()
                    ConfigurationSection()
                    BuildSection()
                    LogSection()
                }
                .padding(.horizontal, 26)
                .padding(.top, 22)
                .padding(.bottom, 30)
            }

            StatusBar()
        }
        .background(Theme.canvas.ignoresSafeArea())
        .foregroundStyle(Theme.text)
    }
}

// MARK: - Header

struct HeaderBar: View {
    @EnvironmentObject var engine: Repackager

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.0"
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Theme.accentDim)
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.35), lineWidth: 1)
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.accentBright)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text("CiscoRepackager")
                    .font(.system(size: 20, weight: .bold))
                Text("Cisco Secure Client single-PKG Jamf builder")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecond)
            }

            Spacer()

            Pill(text: version)

            Button("Reset") { withAnimation(.easeOut(duration: 0.2)) { engine.reset() } }
                .buttonStyle(GhostButtonStyle())
                .disabled(engine.busy)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 16)
    }
}

// MARK: - Step rail

struct StepRail: View {
    @EnvironmentObject var engine: Repackager

    private var states: [StepState] {
        let source: StepState = engine.analyzed ? .done : (engine.dmgURL != nil ? .active : .pending)
        let modules: StepState = engine.analyzed ? (engine.selectedCount > 0 ? .done : .active) : .pending
        let config: StepState = engine.analyzed ? .active : .pending
        let build: StepState = engine.lastBuiltPackage != nil ? .done : (engine.canBuild ? .active : .pending)
        return [source, modules, config, build]
    }

    private let labels = ["Source", "Modules", "Configuration", "Build"]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                HStack(spacing: 8) {
                    Circle()
                        .fill(states[index] == .pending ? Theme.textTertiary.opacity(0.4) : Theme.accent)
                        .frame(width: 7, height: 7)
                    Text(label)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(states[index] == .pending ? Theme.textTertiary : Theme.text)
                }
                if index < labels.count - 1 {
                    Rectangle()
                        .fill(states[index] == .done ? Theme.accent.opacity(0.45) : Theme.hairline)
                        .frame(height: 1)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 10)
                }
            }
        }
        .padding(.horizontal, 30)
        .padding(.bottom, 16)
        .animation(.easeOut(duration: 0.25), value: engine.analyzed)
    }
}

// MARK: - 1. Source

struct SourceSection: View {
    @EnvironmentObject var engine: Repackager
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            StepHeader(number: 1, title: "Source",
                       detail: engine.ciscoVersion.isEmpty ? nil : "version \(engine.ciscoVersion)",
                       state: engine.analyzed ? .done : (engine.dmgURL != nil ? .active : .pending))
            Card {
                VStack(spacing: 16) {
                    DropZone(isTargeted: targeted, isFilled: engine.dmgURL != nil) {
                        VStack(spacing: 9) {
                            Image(systemName: engine.analyzed ? "checkmark.circle.fill"
                                                              : (engine.dmgURL == nil ? "arrow.down.doc" : "doc"))
                                .font(.system(size: 28))
                                .foregroundStyle(engine.analyzed ? Theme.accent : Theme.textSecond)

                            if let dmg = engine.dmgURL {
                                Text(dmg.lastPathComponent)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .multilineTextAlignment(.center)
                                Text(dmg.deletingLastPathComponent().path)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.textTertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            } else {
                                Text("Drop the Cisco Secure Client predeploy DMG here")
                                    .font(.system(size: 13.5, weight: .medium))
                                MonoTag(text: "cisco-secure-client-macos-<version>-predeploy-k9.dmg")
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 28)
                    }
                    .onDrop(of: [UTType.fileURL], isTargeted: $targeted) { providers in
                        loadDroppedURL(providers) { url in
                            guard url.pathExtension.lowercased() == "dmg" else { return }
                            withAnimation(.easeOut(duration: 0.2)) { engine.setDMG(url) }
                        }
                        return true
                    }

                    HStack(spacing: 10) {
                        Button("Choose DMG…") { chooseDMG() }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(engine.busy)
                        Spacer()
                        Button {
                            engine.analyze()
                        } label: {
                            HStack(spacing: 7) {
                                if engine.busy && !engine.analyzed {
                                    ProgressView().controlSize(.small).scaleEffect(0.8)
                                    Text("Analyzing…")
                                } else {
                                    Image(systemName: "magnifyingglass")
                                    Text("Analyze")
                                }
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .disabled(engine.dmgURL == nil || engine.busy)
                    }
                }
            }
        }
    }

    private func chooseDMG() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "dmg") ?? .diskImage]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Select"
        if panel.runModal() == .OK, let url = panel.url {
            engine.setDMG(url)
        }
    }
}

// MARK: - 2. Modules

struct ModulesSection: View {
    @EnvironmentObject var engine: Repackager

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                StepHeader(number: 2, title: "Modules",
                           detail: engine.modules.isEmpty ? nil : "\(engine.selectedCount) of \(engine.modules.count) selected",
                           state: engine.analyzed ? (engine.selectedCount > 0 ? .done : .active) : .pending)
            }

            Card(padding: 6) {
                if engine.modules.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 22))
                            .foregroundStyle(Theme.textTertiary)
                        Text("Analyze a DMG to list the modules it contains")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.textSecond)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 34)
                } else {
                    VStack(spacing: 0) {
                        HStack {
                            Text("Toggle what ships in the package")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Theme.textTertiary)
                            Spacer()
                            Button("Select all") { setAll(true) }
                                .buttonStyle(LinkButtonStyle())
                            Text("·").foregroundStyle(Theme.textTertiary)
                            Button("VPN only") { resetToDefault() }
                                .buttonStyle(LinkButtonStyle())
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, 8)

                        ForEach($engine.modules) { $module in
                            ModuleRow(module: $module)
                            if module.id != engine.modules.last?.id {
                                Divider().overlay(Theme.hairline).padding(.leading, 62)
                            }
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
        }
    }

    private func setAll(_ value: Bool) {
        withAnimation(.easeOut(duration: 0.2)) {
            for index in engine.modules.indices where !engine.modules[index].required {
                engine.modules[index].enabled = value
            }
        }
    }

    private func resetToDefault() {
        withAnimation(.easeOut(duration: 0.2)) {
            for index in engine.modules.indices where !engine.modules[index].required {
                engine.modules[index].enabled =
                    ModuleCatalog.defaultEnabled.contains(engine.modules[index].id)
            }
        }
    }
}

struct ModuleRow: View {
    @Binding var module: CiscoModule
    @EnvironmentObject var engine: Repackager
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: module.symbol, active: module.enabled)

            VStack(alignment: .leading, spacing: 4) {
                Text(module.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(module.enabled ? Theme.text : Theme.text.opacity(0.7))
                HStack(spacing: 7) {
                    Text(module.blurb)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textSecond)
                    MonoTag(text: module.id)
                }
            }

            Spacer(minLength: 12)

            if module.required {
                Pill(text: "Required", tint: Theme.accent, filled: true)
                    .help("The package marks this choice as mandatory — it is always installed.")
            } else {
                Toggle("", isOn: $module.enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(Theme.accent)
                    .disabled(engine.busy)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(hovering ? Color.white.opacity(0.03) : Color.clear)
                .padding(.horizontal, 6)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

// MARK: - 3. Configuration

struct ConfigurationSection: View {
    @EnvironmentObject var engine: Repackager
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            StepHeader(number: 3, title: "Configuration",
                       detail: engine.orgInfoURL != nil ? "OrgInfo.json attached" : "optional",
                       state: engine.analyzed ? .active : .pending)

            Card {
                VStack(alignment: .leading, spacing: 18) {

                    DropZone(isTargeted: targeted, isFilled: engine.orgInfoURL != nil) {
                        HStack(spacing: 14) {
                            Image(systemName: engine.orgInfoURL == nil ? "doc.badge.arrow.up" : "checkmark.circle.fill")
                                .font(.system(size: 22))
                                .foregroundStyle(engine.orgInfoURL == nil ? Theme.textSecond : Theme.accent)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(engine.orgInfoURL?.lastPathComponent ?? "Drop OrgInfo.json here")
                                    .font(.system(size: 13.5, weight: .semibold))
                                Text("Optional Secure Access / Umbrella organization profile")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.textSecond)
                            }
                            Spacer()
                            if engine.orgInfoURL != nil {
                                Button("Remove") { engine.orgInfoURL = nil }
                                    .buttonStyle(LinkButtonStyle())
                                    .disabled(engine.busy)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 18)
                    }
                    .onDrop(of: [UTType.fileURL], isTargeted: $targeted) { providers in
                        loadDroppedURL(providers) { url in
                            guard url.pathExtension.lowercased() == "json" else { return }
                            withAnimation(.easeOut(duration: 0.2)) { engine.orgInfoURL = url }
                        }
                        return true
                    }

                    Button("Choose OrgInfo.json…") { chooseJSON() }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(engine.busy)

                    Divider().overlay(Theme.hairline)

                    SettingRow(symbol: "network.slash",
                               title: "Disable VPN functionality",
                               subtitle: "Writes DisableVPN into ACTransforms.xml",
                               isOn: $engine.disableVPN,
                               disabled: engine.busy)

                    SettingRow(symbol: "hand.raised",
                               title: "Disable Customer Experience Feedback",
                               subtitle: "Writes DisableCustomerExperienceFeedback into ACTransforms.xml",
                               isOn: $engine.disableCEF,
                               disabled: engine.busy)

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                        Text("The Core & AnyConnect VPN module can remain installed while VPN functionality is disabled. This is required for supported Umbrella-only deployments.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.textSecond)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Divider().overlay(Theme.hairline)

                    VStack(alignment: .leading, spacing: 7) {
                        Text("PACKAGE IDENTIFIER")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.textTertiary)
                        TextField("com.example.ciscosecureclient", text: $engine.packageIdentifier)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, design: .monospaced))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(Theme.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Theme.hairline, lineWidth: 1))
                            .disabled(engine.busy)
                    }
                }
            }
        }
    }

    private func chooseJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Select"
        if panel.runModal() == .OK, let url = panel.url {
            engine.orgInfoURL = url
        }
    }
}

struct SettingRow: View {
    let symbol: String
    let title: String
    let subtitle: String
    @Binding var isOn: Bool
    var disabled: Bool = false

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: symbol, active: isOn)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecond)
            }
            Spacer(minLength: 12)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Theme.accent)
                .disabled(disabled)
        }
    }
}

// MARK: - 4. Build

struct BuildSection: View {
    @EnvironmentObject var engine: Repackager

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            StepHeader(number: 4, title: "Build for Jamf",
                       state: engine.lastBuiltPackage != nil ? .done : (engine.canBuild ? .active : .pending))

            Card {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .center, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(engine.analyzed
                                 ? "\(engine.modules.count) selectable modules found"
                                 : "Waiting for a DMG")
                                .font(.system(size: 14.5, weight: .semibold))

                            if engine.analyzed {
                                HStack(spacing: 7) {
                                    Pill(text: engine.volumeName)
                                    Pill(text: "v\(engine.ciscoVersion)", tint: Theme.accent, filled: true)
                                    Pill(text: "\(engine.selectedCount) modules")
                                }
                                Text("Output: one Jamf PKG. No separate After script is required.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.textSecond)
                            }
                        }
                        Spacer(minLength: 12)
                        Button {
                            savePanel()
                        } label: {
                            HStack(spacing: 7) {
                                if engine.busy && engine.analyzed {
                                    ProgressView().controlSize(.small).scaleEffect(0.8)
                                    Text("Building…")
                                } else {
                                    Image(systemName: "shippingbox")
                                    Text("Build Jamf Package…")
                                }
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!engine.canBuild)
                    }

                    if let built = engine.lastBuiltPackage {
                        HStack(spacing: 11) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(built.lastPathComponent)
                                    .font(.system(size: 12.5, weight: .semibold))
                                Text(built.deletingLastPathComponent().path)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.textTertiary)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            Button("Reveal in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([built])
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                        .padding(13)
                        .background(Theme.accent.opacity(0.07),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Theme.accent.opacity(0.28), lineWidth: 1))
                    }
                }
            }
        }
    }

    private func savePanel() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = engine.suggestedFileName
        panel.allowedContentTypes = [UTType(filenameExtension: "pkg") ?? .data]
        panel.prompt = "Build"
        if panel.runModal() == .OK, let url = panel.url {
            engine.build(to: url)
        }
    }
}

// MARK: - Log

struct LogSection: View {
    @EnvironmentObject var engine: Repackager

    private var lines: [(id: Int, text: String)] {
        engine.logText
            .split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
            .map { ($0.offset, String($0.element)) }
    }

    private func colour(for line: String) -> Color {
        if line.hasPrefix("ERROR") { return Theme.danger }
        if line.hasPrefix("✅") { return Theme.accentBright }
        if line.hasPrefix("•") { return Theme.accent.opacity(0.85) }
        return Color.white.opacity(0.78)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                Image(systemName: "terminal")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textSecond)
                Text("Build log").font(.system(size: 15, weight: .semibold))
                Spacer()
                if !engine.logText.isEmpty {
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(engine.logText, forType: .string)
                    }
                    .buttonStyle(LinkButtonStyle())
                }
            }

            Card(padding: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            if engine.logText.isEmpty {
                                Text("Nothing yet.")
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(Theme.textTertiary)
                            } else {
                                ForEach(lines, id: \.id) { line in
                                    Text(line.text.isEmpty ? " " : line.text)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(colour(for: line.text))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }
                            }
                            Color.clear.frame(height: 1).id("logEnd")
                        }
                        .padding(14)
                    }
                    .frame(height: 170)
                    .onChange(of: engine.logText) { _ in
                        withAnimation { proxy.scrollTo("logEnd", anchor: .bottom) }
                    }
                }
            }
        }
    }
}

// MARK: - Status bar

struct StatusBar: View {
    @EnvironmentObject var engine: Repackager

    private var message: String {
        if engine.busy { return engine.analyzed ? "Building package…" : "Analyzing disk image…" }
        if engine.lastBuiltPackage != nil { return "Package ready for Jamf" }
        if engine.analyzed { return "Ready to build" }
        if engine.dmgURL != nil { return "DMG selected — press Analyze" }
        return "Waiting for a DMG"
    }

    private var dot: Color {
        if engine.busy { return Color.orange }
        if engine.analyzed || engine.lastBuiltPackage != nil { return Theme.accent }
        return Theme.textTertiary
    }

    var body: some View {
        VStack(spacing: 0) {
            Divider().overlay(Theme.hairline)
            HStack(spacing: 9) {
                Circle().fill(dot).frame(width: 6, height: 6)
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecond)
                Spacer()
                if engine.busy {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 9)
        }
        .background(Color.black.opacity(0.25))
    }
}

// MARK: - Drop helper

func loadDroppedURL(_ providers: [NSItemProvider], completion: @escaping (URL) -> Void) {
    guard let provider = providers.first else { return }
    provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
        var resolved: URL?
        if let data = item as? Data {
            resolved = URL(dataRepresentation: data, relativeTo: nil)
        } else if let url = item as? URL {
            resolved = url
        }
        if let resolved {
            DispatchQueue.main.async { completion(resolved) }
        }
    }
}
