import Foundation

/// Reviewed workflow routing, not a Wine compatibility certification.
public struct CAWorkflow: Identifiable, Equatable, Sendable {
    public enum Route: String, Sendable {
        case managedLocal = "Managed local runner · macOS Node (127.0.0.1)"
        case windowsTrial = "Separate Windows trial"
        case java = "Java utility · check publisher requirements"
        case office = "Windows Excel required"
        case signing = "Browser & native signing components"
    }
    public let id: String
    public let name: String
    public let symbol: String
    public let route: Route
    public let summary: String
    public let checks: [String]
    public let source: URL
    public var allowsWindowsTrial: Bool { route == .windowsTrial }
    public var allowsManagedGST: Bool { id == "gst" && route == .managedLocal }
    public var trialNotes: String {
        "CA utility trial — not verified in Portico. " + checks.joined(separator: " ")
    }
    public static let reviewed = "21 December 2026"
    public static let catalog: [Self] = [
        .init(id: "itr", name: "Income Tax — ITR Offline Utility", symbol: "doc.text", route: .windowsTrial,
              summary: "ITD publishes both a Windows MSI and a native Apple Silicon Mac DMG. Tested AY 2026–27 v1.2.5 Windows MSI installs in Wine but launch fails with a WebView2 sharing violation; ITD's Mac 1.2.5 DMG currently ships with an ad-hoc linker signature rejected by Gatekeeper (Portico never strips signatures or bypasses Gatekeeper).",
              checks: ["Check the official ITD portal for a properly Developer ID signed Mac release before launching.", "If testing the Windows MSI in Wine, keep it in its own separate trial environment with dummy data.", "Verify import, validation, JSON export, reopening and portal signing separately before client use."],
              source: URL(string: "https://www.incometax.gov.in/iec/foportal/downloads/income-tax-returns")!),
        .init(id: "gst", name: "GST — Returns Offline Tool", symbol: "tablecells", route: .managedLocal,
              summary: "The official Inno Setup 5.5.3 installer crashes under Wine, but the tool itself is a local Node.js/Angular web app. Portico unpacks the official ZIP/EXE via innoextract and runs the unmodified app on 127.0.0.1 with a preload that prevents LAN exposure and fixes GSTN's async export-folder race. Dummy B2B save, View Summary, JSON export and restart-reopen passed on v3.2.4; portal upload, DSC signing and Excel templates still require separate verification.",
              checks: ["Download the official ZIP from gst.gov.in and verify its SHA-256 checksum.", "Note GSTN's UI omits Nil Rated and Documents Issued from View Summary totals, though saved entries are written to the return JSON.", "Verify exported JSON acceptance and portal signing separately before filing client returns."],
              source: URL(string: "https://www.gst.gov.in/download/returns")!),
        .init(id: "tds", name: "TDS / TCS — Protean RPU & FVU", symbol: "checkmark.seal", route: .java,
              summary: "Protean distributes Java utilities. Select the package for the applicable financial or tax year and keep the complete RPU/FVU distribution together. Portico does not currently launch JAR files or manage Java.",
              checks: ["Use the matching current RPU and FVU package, not an isolated replacement JAR.", "Check the downloaded README for Java and OS requirements; Mac support is not established here.", "Validate sample input and inspect the generated output before using client files."],
              source: URL(string: "https://tinpan.proteantech.in/downloads/e-tds/eTDS-download-regular.html")!),
        .init(id: "excel", name: "Income Tax — Excel Utilities", symbol: "doc.badge.gearshape", route: .office,
              summary: "ITD lists macro-enabled Windows Excel and .NET requirements. Mac Excel, LibreOffice and a Wine installation alone do not establish support for these workbooks. Portico does not provision Microsoft Office.",
              checks: ["Check the exact workbook's Windows Excel and .NET requirements.", "Use licensed, supported Windows Excel; test macros and generated output.", "Enable macros only for a verified official workbook; do not weaken global macro settings."],
              source: URL(string: "https://www.incometax.gov.in/iec/foportal/downloads/income-tax-returns/read-general-instrutions")!),
        .init(id: "mca", name: "MCA — V3 & DSC", symbol: "building.columns", route: .signing,
              summary: "Use the MCA portal and its current DSC instructions. eMudhra offers a Mac x64 emBridge build, but that alone does not verify your Mac, USB token driver or portal combination. Windows token drivers are not provided by Portico.",
              checks: ["Follow MCA's current signer download instructions.", "Confirm token middleware support for your exact macOS and processor with the token vendor.", "Test certificate detection and portal signing separately; never store the token PIN in Portico."],
              source: URL(string: "https://www.mca.gov.in/")!),
        .init(id: "dsc", name: "DSC — emBridge & USB Tokens", symbol: "signature", route: .signing,
              summary: "Prefer the portal-approved native Mac signing component where supported. emBridge and emSigner are not interchangeable. A Wine prefix is not a Windows USB-driver solution.",
              checks: ["Identify the portal's required signer and token model before installation.", "Verify the publisher's Mac architecture and token-driver support.", "If unsupported, use a tested supported Windows machine; do not disable browser or OS security."],
              source: URL(string: "https://embridge.emudhra.com/")!)
    ]
    public static func matching(_ query: String) -> [Self] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return catalog.filter { query.isEmpty || ($0.name + " " + $0.summary + " " + $0.route.rawValue).localizedCaseInsensitiveContains(query) }
    }
}
