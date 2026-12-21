import XCTest
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import PorticoCore

final class ShortcutAndNetworkTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("Portico-ShortcutNet-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testLaunchURLRoundTripAndStrictParsing() {
        let id = UUID()
        let url = PorticoLaunchURL.url(for: id)
        XCTAssertEqual(url.scheme, "portico")
        XCTAssertEqual(PorticoLaunchURL.parse(url), id)
        XCTAssertEqual(PorticoLaunchURL.parse(URL(string: "PORTICO://LAUNCH/\(id.uuidString.lowercased())")!), id)
        XCTAssertNil(PorticoLaunchURL.parse(URL(string: "https://launch/\(id.uuidString)")!))
        XCTAssertNil(PorticoLaunchURL.parse(URL(string: "portico://other/\(id.uuidString)")!))
        XCTAssertNil(PorticoLaunchURL.parse(URL(string: "portico://launch/not-a-uuid")!))
        XCTAssertNil(PorticoLaunchURL.parse(URL(string: "portico://launch/\(id.uuidString)/extra")!))
    }

    func testSanitizedBundleNameRejectsTraversalAndEmptyNames() {
        XCTAssertEqual(AppShortcut.sanitizedBundleName(for: "TallyPrime 5.1"), "TallyPrime 5.1")
        XCTAssertEqual(AppShortcut.sanitizedBundleName(for: "../Evil:App/Name"), "Evil App Name")
        XCTAssertEqual(AppShortcut.sanitizedBundleName(for: "   ...   "), "Windows App")
    }

    func testICNSEncodingProducesValidHeaderAndRejectsCorruptInput() throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        let img = ctx.makeImage()!
        let png = NSMutableData()
        let dest = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, img, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))

        let icns = try XCTUnwrap(AppShortcut.createICNS(from: png as Data))
        XCTAssertEqual(String(decoding: icns.prefix(4), as: UTF8.self), "icns")
        XCTAssertGreaterThan(icns.count, 100)
        XCTAssertNil(AppShortcut.createICNS(from: Data("not an image".utf8)))
    }

    func testShortcutCreateUpdateProtectUnrelatedAndRemove() throws {
        let dir = root.appendingPathComponent("Portico Apps")
        let profile = AppProfile(name: "TallyPrime 5.1", runtimePath: "/runtime/wine", executablePath: "Program Files/TallyPrime/tally.exe")
        let bundle = try AppShortcut.createOrUpdate(profile: profile, executable: nil, in: dir, sign: false)
        XCTAssertTrue(FileManager.default.fileExists(atPath: bundle.appendingPathComponent("Contents/MacOS/launch").path))
        XCTAssertEqual(AppShortcut.ownedProfileID(at: bundle), profile.id)

        let script = try String(contentsOf: bundle.appendingPathComponent("Contents/MacOS/launch"), encoding: .utf8)
        XCTAssertTrue(script.contains("portico://launch/\(profile.id.uuidString)"))

        // Must refuse to overwrite an unrelated app with the same filename.
        let foreign = dir.appendingPathComponent("Foreign App.app")
        try FileManager.default.createDirectory(at: foreign.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let foreignProfile = AppProfile(name: "Foreign App", runtimePath: "/runtime/wine")
        XCTAssertThrowsError(try AppShortcut.createOrUpdate(profile: foreignProfile, executable: nil, in: dir, sign: false))

        // Renaming replaces old shortcut cleanly, and remove deletes it.
        var renamed = profile; renamed.name = "TallyPrime Office"
        let bundle2 = try AppShortcut.createOrUpdate(profile: renamed, executable: nil, in: dir, sign: false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: bundle.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: bundle2.path))
        AppShortcut.remove(for: profile.id, in: dir)
        XCTAssertFalse(FileManager.default.fileExists(atPath: bundle2.path))
    }

    func testTallyGatewayInspectionAndSafeLocalhostFix() throws {
        let prefix = root.appendingPathComponent("prefix")
        let tpDir = prefix.appendingPathComponent("drive_c/Program Files/TallyPrime")
        try FileManager.default.createDirectory(at: tpDir, withIntermediateDirectories: true)
        let iniURL = tpDir.appendingPathComponent("tally.ini")
        let sample = """
        [TALLY]
        Tally Gateway Server=MACBOOKPRO:9999
        Data=C:\\TallyData
        ServerPort=9000
        """
        try sample.write(to: iniURL, atomically: true, encoding: .utf8)

        let issue = try XCTUnwrap(NetworkDiagnostics.inspectTallyGateway(prefixURL: prefix, hostResolver: { host in
            host == "localhost"
        }))
        XCTAssertEqual(issue.configuredHost, "MACBOOKPRO")
        XCTAssertEqual(issue.configuredPort, "9999")
        XCTAssertEqual(issue.recommendedValue, "localhost:9999")

        let backup = try NetworkDiagnostics.fixTallyGatewayToLocalhost(issue: issue)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup.path))
        let updated = try String(contentsOf: iniURL, encoding: .utf8)
        XCTAssertTrue(updated.contains("Tally Gateway Server=localhost:9999"))
        XCTAssertTrue(updated.contains("Data=C:\\TallyData"))
        XCTAssertTrue(updated.contains("ServerPort=9000"))
        XCTAssertNil(NetworkDiagnostics.inspectTallyGateway(prefixURL: prefix, hostResolver: { _ in false }))
    }

    func testReadMacDriverSettingsFromUserReg() async throws {
        let store = try LibraryStore(rootURL: root.appendingPathComponent("lib"))
        let profile = AppProfile(name: "Test", runtimePath: "/runtime/wine")
        let prefix = store.prefixURL(for: profile)
        try FileManager.default.createDirectory(at: prefix, withIntermediateDirectories: true)
        let reg = """
        WINE REGISTRY Version 2

        [Software\\\\Wine\\\\Mac Driver] 1700000000
        "Decorated"="N"
        "RetinaMode"="Y"
        """
        try reg.write(to: prefix.appendingPathComponent("user.reg"), atomically: true, encoding: .utf8)
        let service = WineService(store: store)
        let parsed = await service.readMacDriverSettings(profile: profile)
        XCTAssertEqual(parsed, WineService.MacDriverWindowSettings(decorated: false, retinaMode: true))
    }
}
