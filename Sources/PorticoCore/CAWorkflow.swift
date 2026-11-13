import Foundation

/// Reviewed workflow routing, not a Wine compatibility certification.
public struct CAWorkflow: Identifiable, Equatable, Sendable {
    public enum Route: String, Sendable {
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
    public var trialNotes: String {
        "CA utility trial — not verified in Portico. " + checks.joined(separator: " ")
    }
    public static let reviewed = "13 November 2026"
    public static let catalog: [Self] = [
        .init(id: "itr", name: "Income Tax — ITR Offline Utility", symbol: "doc.text", route: .windowsTrial,
              summary: "Choose the exact assessment year and form on the official portal. ITD's general instructions exclude Windows on ARM; a Windows ARM VM is not automatically a supported fallback. Wine operation is unverified.",
              checks: ["Match the utility, schema and assessment year.", "Test import, validation, JSON export and reopening using dummy data.", "Verify upload and signing separately on a publisher-supported system before client use."],
              source: URL(string: "https://www.incometax.gov.in/iec/foportal/downloads/income-tax-returns")!),
        .init(id: "gst", name: "GST — Returns Offline Tool", symbol: "tablecells", route: .windowsTrial,
              summary: "Prepare return data offline, then use the GST portal for submission. Installation, local-browser integration and Excel template handling need separate testing in Wine.",
              checks: ["Read the current download's requirements and extract its complete ZIP first.", "Use sample CSV data to test import, validation, JSON export and reopening.", "Do not treat exported JSON as a filed return; verify portal acceptance and signing separately."],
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
