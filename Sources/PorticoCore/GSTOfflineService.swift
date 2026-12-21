import Foundation
import CryptoKit
import Darwin

public struct GSTHostTools: Equatable, Sendable {
    public let nodePath: String?
    public let innoextractPath: String?
    public let unzipPath: String?

    public init(nodePath: String?, innoextractPath: String?, unzipPath: String?) {
        self.nodePath = nodePath
        self.innoextractPath = innoextractPath
        self.unzipPath = unzipPath
    }

    public var canRun: Bool { nodePath != nil }
    public var canExtractInstaller: Bool { innoextractPath != nil && unzipPath != nil }
}

public struct GSTOfflineInstallInfo: Codable, Equatable, Sendable {
    public let sourceFileName: String
    public let sourceSHA256: String?
    public let installedAt: Date
    public let detectedVersion: String?

    public init(sourceFileName: String, sourceSHA256: String?, installedAt: Date = Date(), detectedVersion: String?) {
        self.sourceFileName = sourceFileName
        self.sourceSHA256 = sourceSHA256
        self.installedAt = installedAt
        self.detectedVersion = detectedVersion
    }
}

public struct GSTOfflineRunningSession: Equatable, Sendable {
    public let port: UInt16
    public let url: URL
    public let pid: Int32
    public let logURL: URL
}

public final class GSTOfflineService: @unchecked Sendable {
    public let rootURL: URL
    public var appURL: URL { rootURL.appendingPathComponent("app") }
    public var metadataURL: URL { rootURL.appendingPathComponent("metadata.json") }
    public var preloadURL: URL { rootURL.appendingPathComponent("portico-gst-preload.cjs") }
    public var logURL: URL { rootURL.appendingPathComponent("Logs/gst-offline.log") }
    public var userDataURL: URL { appURL.appendingPathComponent("public/userData") }
    public var generatedFileURL: URL { appURL.appendingPathComponent("public/generatedFile") }

    private let lock = NSLock()
    private var activeProcess: Process?
    private var activeSession: GSTOfflineRunningSession?

    public init(libraryRoot: URL) {
        self.rootURL = libraryRoot.standardizedFileURL
            .appendingPathComponent("CAUtilities")
            .appendingPathComponent("GSTOffline")
    }

    public static let preloadScript: String = """
    'use strict';
    const net = require('node:net');
    const fs = require('node:fs');
    const path = require('node:path');

    // Enforce loopback-only binding (127.0.0.1) and numeric TCP ports.
    const originalListen = net.Server.prototype.listen;
    net.Server.prototype.listen = function(port, ...args) {
      if (typeof port !== 'number' && !/^\\d+$/.test(String(port))) {
        throw new Error('Portico GST preload refused non-numeric listener.');
      }
      const callbacks = args.filter(a => typeof a === 'function');
      return originalListen.call(this, Number(port), '127.0.0.1', ...callbacks);
    };

    // Fix GSTN offline.js async race where mkdirp(single_dir, cb) is immediately
    // followed by fs.writeFile(single_dir + ...) outside the callback.
    // Keeps all original vendor files unmodified while ensuring output dirs exist.
    const appRoot = process.cwd();
    const publicRoot = path.resolve(appRoot, 'public') + path.sep;
    const originalWriteFile = fs.writeFile;
    fs.writeFile = function(file, ...rest) {
      if (typeof file === 'string') {
        const resolved = path.resolve(appRoot, file);
        if (resolved.startsWith(publicRoot)) {
          const dir = path.dirname(resolved);
          if (!fs.existsSync(dir)) {
            fs.mkdirSync(dir, { recursive: true });
          }
        }
      }
      return originalWriteFile.call(this, file, ...rest);
    };
    """

    public static func detectHostTools(extraSearchPaths: [String] = []) -> GSTHostTools {
        let envPaths = (ProcessInfo.processInfo.environment["PATH"] ?? "")
            .split(separator: ":")
            .map(String.init)
        let standardPaths = extraSearchPaths + [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin"
        ] + envPaths
        return GSTHostTools(
            nodePath: locateExecutable(named: "node", searchPaths: standardPaths),
            innoextractPath: locateExecutable(named: "innoextract", searchPaths: standardPaths),
            unzipPath: locateExecutable(named: "unzip", searchPaths: standardPaths)
        )
    }

    private static func locateExecutable(named name: String, searchPaths: [String]) -> String? {
        let fm = FileManager.default
        var seen = Set<String>()
        for dir in searchPaths where !dir.isEmpty {
            guard seen.insert(dir).inserted else { continue }
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent(name).path
            if fm.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    public func installInfo() -> GSTOfflineInstallInfo? {
        guard isInstalled else { return nil }
        guard let data = try? Data(contentsOf: metadataURL),
              let info = try? JSONDecoder().decode(GSTOfflineInstallInfo.self, from: data) else {
            return GSTOfflineInstallInfo(
                sourceFileName: "Imported GST Offline Tool",
                sourceSHA256: nil,
                installedAt: Date(),
                detectedVersion: Self.detectVersion(in: appURL)
            )
        }
        return info
    }

    public var isInstalled: Bool {
        Self.isValidAppDirectory(appURL)
    }

    public var runningSession: GSTOfflineRunningSession? {
        lock.lock()
        defer { lock.unlock() }
        if let proc = activeProcess, !proc.isRunning {
            activeProcess = nil
            activeSession = nil
        }
        return activeSession
    }

    public static func isValidAppDirectory(_ dir: URL) -> Bool {
        let fm = FileManager.default
        let required = ["app.js", "package.json", "routes/users.js", "public"]
        return required.allSatisfy { fm.fileExists(atPath: dir.appendingPathComponent($0).path) }
    }

    public func install(from sourceURL: URL, tools: GSTHostTools = detectHostTools()) throws -> GSTOfflineInstallInfo {
        guard runningSession == nil else {
            throw PorticoError.message("Stop the running GST Offline Tool before importing or updating it.")
        }
        let fm = FileManager.default
        let resolvedSource = sourceURL.resolvingSymlinksInPath().standardizedFileURL
        guard fm.fileExists(atPath: resolvedSource.path) else {
            throw PorticoError.message("The selected file could not be found.")
        }

        try fm.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let staging = rootURL.appendingPathComponent(".staging-\(UUID().uuidString)")
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        var isDir: ObjCBool = false
        fm.fileExists(atPath: resolvedSource.path, isDirectory: &isDir)

        let extractedAppDir: URL
        let sha256: String?
        if isDir.boolValue {
            sha256 = nil
            let candidate = Self.isValidAppDirectory(resolvedSource)
                ? resolvedSource
                : resolvedSource.appendingPathComponent("app")
            guard Self.isValidAppDirectory(candidate) else {
                throw PorticoError.message("The selected folder does not contain a valid GST Offline Tool (app.js, package.json, routes/users.js, public/).")
            }
            let copied = staging.appendingPathComponent("app")
            try fm.copyItem(at: candidate, to: copied)
            extractedAppDir = copied
        } else {
            sha256 = try Self.sha256(of: resolvedSource)
            let ext = resolvedSource.pathExtension.lowercased()
            let exeURL: URL
            if ext == "zip" {
                guard let unzip = tools.unzipPath else {
                    throw PorticoError.message("macOS unzip (/usr/bin/unzip) was not found.")
                }
                let unzipDir = staging.appendingPathComponent("unzipped")
                try fm.createDirectory(at: unzipDir, withIntermediateDirectories: true)
                try Self.runCommand(executable: unzip, arguments: ["-q", resolvedSource.path, "-d", unzipDir.path])
                guard let foundExe = Self.findFirstExecutable(in: unzipDir) else {
                    throw PorticoError.message("No GST Offline Tool installer (.exe) was found inside the selected ZIP archive.")
                }
                exeURL = foundExe
            } else if ext == "exe" {
                exeURL = resolvedSource
            } else {
                throw PorticoError.message("Select the official GST Returns Offline Tool .zip archive or .exe installer.")
            }

            guard let innoextract = tools.innoextractPath else {
                throw PorticoError.message("innoextract is required to unpack the official GST Inno Setup installer. Install it via Homebrew (brew install innoextract) and try again.")
            }
            let innoOut = staging.appendingPathComponent("inno")
            try fm.createDirectory(at: innoOut, withIntermediateDirectories: true)
            try Self.runCommand(executable: innoextract, arguments: ["--silent", "--output-dir", innoOut.path, exeURL.path])

            let candidate = innoOut.appendingPathComponent("app")
            guard Self.isValidAppDirectory(candidate) else {
                throw PorticoError.message("The extracted installer does not contain the expected GST Offline Tool files (app.js, package.json, routes/users.js, public/).")
            }
            extractedAppDir = candidate
        }

        // Preserve any previously saved userData and generatedFile across updates.
        for preservedSubpath in ["public/userData", "public/generatedFile"] {
            let existing = appURL.appendingPathComponent(preservedSubpath)
            let target = extractedAppDir.appendingPathComponent(preservedSubpath)
            if fm.fileExists(atPath: existing.path) {
                try? fm.removeItem(at: target)
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: existing, to: target)
            } else {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
            }
        }

        let detectedVersion = Self.detectVersion(in: extractedAppDir)
        let info = GSTOfflineInstallInfo(
            sourceFileName: resolvedSource.lastPathComponent,
            sourceSHA256: sha256,
            installedAt: Date(),
            detectedVersion: detectedVersion
        )

        let backupOld = rootURL.appendingPathComponent(".previous-\(UUID().uuidString)")
        let hadExisting = fm.fileExists(atPath: appURL.path)
        if hadExisting {
            try fm.moveItem(at: appURL, to: backupOld)
        }
        do {
            try fm.moveItem(at: extractedAppDir, to: appURL)
            try writePreloadScript()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(info).write(to: metadataURL, options: .atomic)
            if hadExisting { try? fm.removeItem(at: backupOld) }
        } catch {
            if !fm.fileExists(atPath: appURL.path), hadExisting, fm.fileExists(atPath: backupOld.path) {
                try? fm.moveItem(at: backupOld, to: appURL)
            }
            throw error
        }

        return info
    }

    public func writePreloadScript() throws {
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try Data(Self.preloadScript.utf8).write(to: preloadURL, options: .atomic)
    }

    public func start(tools: GSTHostTools = detectHostTools(), preferredPort: UInt16? = nil) async throws -> GSTOfflineRunningSession {
        if let existing = runningSession {
            return existing
        }
        guard isInstalled else {
            throw PorticoError.message("Import the official GST Returns Offline Tool ZIP or EXE first.")
        }
        guard let nodePath = tools.nodePath else {
            throw PorticoError.message("Node.js is required to run the GST Offline Tool natively on macOS. Install Node.js (for example via Homebrew: brew install node) and try again.")
        }

        try writePreloadScript()
        let fm = FileManager.default
        try fm.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createDirectory(at: userDataURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: generatedFileURL, withIntermediateDirectories: true)

        let port = try preferredPort ?? Self.allocateLoopbackPort()
        if !fm.fileExists(atPath: logURL.path) {
            fm.createFile(atPath: logURL.path, contents: nil)
        } else {
            try Data().write(to: logURL)
        }
        let logHandle = try FileHandle(forWritingTo: logURL)
        defer { try? logHandle.close() }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: nodePath)
        process.arguments = ["--require", preloadURL.path, "app.js"]
        process.currentDirectoryURL = appURL
        var env = ProcessInfo.processInfo.environment
        env["PORT"] = String(port)
        process.environment = env
        process.standardOutput = logHandle
        process.standardError = logHandle

        try process.run()
        let url = URL(string: "http://127.0.0.1:\(port)")!
        let session = GSTOfflineRunningSession(port: port, url: url, pid: process.processIdentifier, logURL: logURL)

        register(process: process, session: session)

        let healthy = await waitForHealth(port: port, process: process, timeoutSeconds: 8.0)
        if !healthy {
            stopSync()
            let tail = WineService.tail(logURL)
            let detail = tail.isEmpty ? "The local GST Node server did not respond on http://127.0.0.1:\(port)/health." : tail
            throw PorticoError.message("GST Offline Tool failed to start cleanly. \(detail)")
        }
        return session
    }

    private func register(process: Process, session: GSTOfflineRunningSession) {
        lock.lock()
        activeProcess = process
        activeSession = session
        lock.unlock()
    }

    public func stop() async {
        await Task.detached(priority: .userInitiated) {
            self.stopSync()
        }.value
    }

    public func stopSync() {
        lock.lock()
        let proc = activeProcess
        activeProcess = nil
        activeSession = nil
        lock.unlock()

        guard let proc, proc.isRunning else { return }
        proc.terminate()
        let deadline = Date().addingTimeInterval(2.0)
        while proc.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if proc.isRunning {
            kill(proc.processIdentifier, SIGKILL)
            proc.waitUntilExit()
        }
    }

    public func removeInstallation() throws {
        guard runningSession == nil else {
            throw PorticoError.message("Stop the running GST Offline Tool before removing it.")
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: rootURL.path) {
            try fm.removeItem(at: rootURL)
        }
    }

    private func waitForHealth(port: UInt16, process: Process, timeoutSeconds: Double) async -> Bool {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 1.0
        config.timeoutIntervalForResource = 1.5
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let healthURL = URL(string: "http://127.0.0.1:\(port)/health")!
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            if !process.isRunning { return false }
            do {
                let (_, response) = try await session.data(from: healthURL)
                if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                    return true
                }
            } catch {
                // Server is still booting.
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        return false
    }

    public static func allocateLoopbackPort() throws -> UInt16 {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw PorticoError.message("Could not allocate a local loopback port.")
        }
        defer { close(fd) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            throw PorticoError.message("Could not bind a local loopback port on 127.0.0.1.")
        }

        var boundAddr = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &boundAddr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                getsockname(fd, sockPtr, &len)
            }
        }
        guard nameResult == 0 else {
            throw PorticoError.message("Could not read the assigned local loopback port.")
        }
        return UInt16(bigEndian: boundAddr.sin_port)
    }

    private static func runCommand(executable: String, arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let stderr = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let errText = String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw PorticoError.message("Tool \(URL(fileURLWithPath: executable).lastPathComponent) failed (exit \(process.terminationStatus)). \(errText)")
        }
    }

    private static func findFirstExecutable(in directory: URL) -> URL? {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }
        var candidates: [URL] = []
        for case let fileURL as URL in enumerator {
            if fileURL.pathExtension.lowercased() == "exe" {
                candidates.append(fileURL)
            }
        }
        return candidates.sorted { $0.path < $1.path }.first
    }

    public static func detectVersion(in appDir: URL) -> String? {
        let commonJS = appDir.appendingPathComponent("utility/common.js")
        if let text = try? String(contentsOf: commonJS, encoding: .utf8),
           let range = text.range(of: #"GST\d+\.\d+\.\d+"#, options: .regularExpression) {
            return String(text[range])
        }
        let pkgJSON = appDir.appendingPathComponent("package.json")
        if let data = try? Data(contentsOf: pkgJSON),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let ver = obj["version"] as? String, !ver.isEmpty {
            return ver
        }
        return nil
    }

    public static func sha256(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
