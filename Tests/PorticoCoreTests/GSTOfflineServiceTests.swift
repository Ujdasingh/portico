import XCTest
@testable import PorticoCore

final class GSTOfflineServiceTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("Portico-GST-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// Minimal stand-in for the GSTN app layout. Uses a tiny Node server, not vendor code.
    private func makeFakeApp(at dir: URL, version: String = "GST9.9.9", writesExport: Bool = false) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir.appendingPathComponent("routes"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dir.appendingPathComponent("public"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dir.appendingPathComponent("utility"), withIntermediateDirectories: true)
        try "module.exports = {};".write(to: dir.appendingPathComponent("routes/users.js"), atomically: true, encoding: .utf8)
        try #"{"name":"GSTR1-Offline","version":"2.2.3"}"#.write(to: dir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        try "var v = \"\(version)\";".write(to: dir.appendingPathComponent("utility/common.js"), atomically: true, encoding: .utf8)
        let exportLine = writesExport
            ? "require('fs').writeFile('./public/generatedFile/nested/dir/out.json', '{}', () => {});"
            : ""
        let server = """
        const http = require('http');
        \(exportLine)
        http.createServer((req, res) => {
          if (req.url === '/health') { res.writeHead(200); res.end('OK'); return; }
          res.writeHead(404); res.end();
        }).listen(process.env.PORT || 3010);
        """
        try server.write(to: dir.appendingPathComponent("app.js"), atomically: true, encoding: .utf8)
    }

    func testAppDirectoryValidationAndVersionDetection() throws {
        let app = root.appendingPathComponent("app")
        XCTAssertFalse(GSTOfflineService.isValidAppDirectory(app))
        try makeFakeApp(at: app, version: "GST3.2.4")
        XCTAssertTrue(GSTOfflineService.isValidAppDirectory(app))
        XCTAssertEqual(GSTOfflineService.detectVersion(in: app), "GST3.2.4")
    }

    func testPreloadEnforcesLoopbackAndScopesDirectoryCreation() {
        let script = GSTOfflineService.preloadScript
        XCTAssertTrue(script.contains("'127.0.0.1'"))
        XCTAssertTrue(script.contains("Portico GST preload refused non-numeric listener"))
        XCTAssertTrue(script.contains("resolved.startsWith(publicRoot)"), "Directory creation must stay inside the app's public/ folder")
        XCTAssertFalse(script.contains("0.0.0.0"))
    }

    func testFolderImportPreservesSavedDataAndRejectsInvalidSource() throws {
        let service = GSTOfflineService(libraryRoot: root.appendingPathComponent("lib"))
        let bad = root.appendingPathComponent("not-gst")
        try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
        XCTAssertThrowsError(try service.install(from: bad))
        XCTAssertFalse(service.isInstalled)

        let source = root.appendingPathComponent("v1/app")
        try makeFakeApp(at: source, version: "GST3.2.4")
        let first = try service.install(from: source.deletingLastPathComponent())
        XCTAssertEqual(first.detectedVersion, "GST3.2.4")
        XCTAssertNil(first.sourceSHA256)
        XCTAssertTrue(service.isInstalled)
        XCTAssertTrue(FileManager.default.fileExists(atPath: service.preloadURL.path))

        let saved = service.userDataURL.appendingPathComponent("27AAAAA0000A1Z2/GSTR1/return.json")
        try FileManager.default.createDirectory(at: saved.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "{\"dummy\":true}".write(to: saved, atomically: true, encoding: .utf8)

        let update = root.appendingPathComponent("v2/app")
        try makeFakeApp(at: update, version: "GST3.2.5")
        let second = try service.install(from: update)
        XCTAssertEqual(second.detectedVersion, "GST3.2.5")
        XCTAssertEqual(try String(contentsOf: saved, encoding: .utf8), "{\"dummy\":true}", "Updating must preserve saved return data")
        XCTAssertEqual(service.installInfo()?.detectedVersion, "GST3.2.5")
    }

    func testLoopbackPortAllocation() throws {
        let port = try GSTOfflineService.allocateLoopbackPort()
        XCTAssertGreaterThan(port, 1024)
    }

    func testStartHealthCheckLoopbackOnlyAndStop() async throws {
        let tools = GSTOfflineService.detectHostTools()
        guard tools.canRun else { throw XCTSkip("Node.js not installed on this host") }
        let service = GSTOfflineService(libraryRoot: root.appendingPathComponent("lib"))
        let source = root.appendingPathComponent("src/app")
        try makeFakeApp(at: source, writesExport: true)
        _ = try service.install(from: source)

        let session = try await service.start(tools: tools)
        XCTAssertEqual(session.url.host, "127.0.0.1")
        XCTAssertNotNil(service.runningSession)
        let (_, response) = try await URLSession.shared.data(from: session.url.appendingPathComponent("health"))
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)

        // The preload created the missing nested export directory before fs.writeFile ran.
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertTrue(FileManager.default.fileExists(atPath: service.generatedFileURL.appendingPathComponent("nested/dir/out.json").path))

        XCTAssertThrowsError(try service.install(from: source), "Refuse updates while running")
        await service.stop()
        XCTAssertNil(service.runningSession)
    }

    func testStartRefusesWithoutInstallOrNode() async throws {
        let service = GSTOfflineService(libraryRoot: root.appendingPathComponent("lib"))
        do { _ = try await service.start(); XCTFail("Expected failure without install") } catch {}
        let source = root.appendingPathComponent("src/app")
        try makeFakeApp(at: source)
        _ = try service.install(from: source)
        let noNode = GSTHostTools(nodePath: nil, innoextractPath: nil, unzipPath: "/usr/bin/unzip")
        do { _ = try await service.start(tools: noNode); XCTFail("Expected failure without Node") } catch {}
    }
}
