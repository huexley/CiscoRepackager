import Foundation

/// One selectable choice inside the Cisco Secure Client distribution package.
struct CiscoModule: Identifiable, Hashable {
    let id: String        // choice identifier, e.g. "choice_anyconnect_vpn"
    let title: String     // human readable name
    let blurb: String     // one-line description
    let symbol: String    // SF Symbol name
    let required: Bool    // locked by the package: always installed, not toggleable
    var enabled: Bool
}

private struct ModuleInfo {
    let title: String
    let blurb: String
    let symbol: String
}

enum ModuleCatalog {

    /// Known Cisco Secure Client / AnyConnect choice identifiers.
    /// Anything not listed here is still shown, with a name derived from the identifier.
    private static let known: [String: ModuleInfo] = [
        "choice_anyconnect_vpn": ModuleInfo(
            title: "Core & AnyConnect VPN",
            blurb: "Required core services and the VPN tunnel agent",
            symbol: "lock.shield"),
        "choice_vpn": ModuleInfo(
            title: "Core & AnyConnect VPN",
            blurb: "Required core services and the VPN tunnel agent",
            symbol: "lock.shield"),
        "choice_dart": ModuleInfo(
            title: "DART",
            blurb: "Diagnostics and Reporting Tool - log bundle collection",
            symbol: "stethoscope"),
        "choice_secure_firewall_posture": ModuleInfo(
            title: "Secure Firewall Posture",
            blurb: "Endpoint posture assessment for Secure Firewall",
            symbol: "checkmark.shield"),
        "choice_posture": ModuleInfo(
            title: "Secure Firewall Posture (HostScan)",
            blurb: "Legacy HostScan posture assessment",
            symbol: "checkmark.shield"),
        "choice_iseposture": ModuleInfo(
            title: "ISE Posture",
            blurb: "Posture and remediation driven by Identity Services Engine",
            symbol: "person.crop.circle.badge.checkmark"),
        "choice_nvm": ModuleInfo(
            title: "Network Visibility Module",
            blurb: "Flow telemetry export (IPFIX) for network analytics",
            symbol: "chart.line.uptrend.xyaxis"),
        "choice_secure_umbrella": ModuleInfo(
            title: "Secure Access / Umbrella",
            blurb: "DNS and web security roaming client",
            symbol: "umbrella"),
        "choice_umbrella": ModuleInfo(
            title: "Secure Access / Umbrella",
            blurb: "DNS and web security roaming client",
            symbol: "umbrella"),
        "choice_thousandeyes": ModuleInfo(
            title: "ThousandEyes Endpoint Agent",
            blurb: "Network path and application experience monitoring",
            symbol: "antenna.radiowaves.left.and.right"),
        "choice_duo": ModuleInfo(
            title: "Duo Security",
            blurb: "Device health and multi-factor authentication agent",
            symbol: "key.horizontal"),
        "choice_zta": ModuleInfo(
            title: "Zero Trust Access",
            blurb: "Per-application access enforcement",
            symbol: "point.3.connected.trianglepath.dotted"),
        "choice_ui": ModuleInfo(
            title: "UI",
            blurb: "The Cisco Secure Client graphical interface",
            symbol: "macwindow"),
        "choice_fireamp": ModuleInfo(
            title: "Secure Endpoint (AMP Enabler)",
            blurb: "Deploys and enables Cisco Secure Endpoint",
            symbol: "bolt.shield"),
        "choice_websecurity": ModuleInfo(
            title: "Web Security",
            blurb: "Legacy web security proxy module",
            symbol: "globe"),
    ]

    /// Modules enabled by default when a DMG is analyzed (VPN only).
    static let defaultEnabled: Set<String> = ["choice_anyconnect_vpn", "choice_vpn"]

    /// Display order - known modules first, unknown ones appended alphabetically.
    private static let order: [String] = [
        "choice_anyconnect_vpn", "choice_vpn",
        "choice_dart",
        "choice_secure_firewall_posture", "choice_posture",
        "choice_iseposture",
        "choice_nvm",
        "choice_secure_umbrella", "choice_umbrella",
        "choice_thousandeyes",
        "choice_duo",
        "choice_zta",
        "choice_fireamp",
        "choice_websecurity",
        "choice_ui",
    ]

    static func module(for identifier: String, required: Bool = false) -> CiscoModule {
        let isDefault = required || defaultEnabled.contains(identifier)
        if let info = known[identifier] {
            return CiscoModule(id: identifier, title: info.title, blurb: info.blurb,
                               symbol: info.symbol, required: required, enabled: isDefault)
        }
        var name = identifier
        if name.hasPrefix("choice_") { name.removeFirst("choice_".count) }
        name = name.replacingOccurrences(of: "_", with: " ")
        let title = name.prefix(1).uppercased() + name.dropFirst()
        return CiscoModule(id: identifier,
                           title: title,
                           blurb: "Module detected in this package",
                           symbol: "puzzlepiece.extension",
                           required: required,
                           enabled: isDefault)
    }

    static func sortIndex(for identifier: String) -> Int {
        order.firstIndex(of: identifier) ?? (order.count + 1)
    }
}

enum RepackError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        }
    }
}
