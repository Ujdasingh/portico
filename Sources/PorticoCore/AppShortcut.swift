import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum PorticoLaunchURL {
    public static let scheme = "portico"
    public static let launchHost = "launch"

    public static func url(for profileID: UUID) -> URL {
        URL(string: "\(scheme)://\(launchHost)/\(profileID.uuidString)")!
    }

    public static func parse(_ url: URL) -> UUID? {
        guard url.scheme?.lowercased() == scheme,
              url.host?.lowercased() == launchHost else { return nil }
        let components = url.pathComponents.filter { $0 != "/" }
        guard components.count == 1 else { return nil }
        return UUID(uuidString: components[0])
    }
}

public enum AppShortcut {
    public static let profileIDKey = "PorticoProfileID"

    public static func defaultDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/Portico Apps")
    }

    public static func sanitizedBundleName(for appName: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/:\\\0\n\r\t")
        let cleaned = appName
            .components(separatedBy: forbidden)
            .joined(separator: " ")
            .replacingOccurrences(of: "..", with: "")
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        let collapsed = cleaned.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        let limited = String(collapsed.prefix(80))
        return limited.isEmpty ? "Windows App" : limited
    }

    public static func bundleURL(for profile: AppProfile, in directory: URL = defaultDirectory()) throws -> URL {
        let name = sanitizedBundleName(for: profile.name) + ".app"
        return try LibraryStore.containedURL(relativePath: name, root: directory)
    }

    public static func existingShortcutURL(for profileID: UUID, in directory: URL = defaultDirectory()) -> URL? {
        guard let items = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return nil }
        for item in items where !item.lastPathComponent.hasPrefix(".") && item.pathExtension.lowercased() == "app" {
            if ownedProfileID(at: item) == profileID { return item }
        }
        return nil
    }

    public static func ownedProfileID(at bundleURL: URL) -> UUID? {
        let plistURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let idString = plist[profileIDKey] as? String else { return nil }
        return UUID(uuidString: idString)
    }

    /// Encodes image data (such as an extracted Windows .ico or PNG) into a multi-size macOS .icns container.
    public static func createICNS(from imageData: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }

        var bestImage: CGImage?
        var bestArea = 0
        for index in 0..<count {
            guard let img = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            let area = img.width * img.height
            if area > bestArea {
                bestArea = area
                bestImage = img
            }
        }
        guard let sourceImage = bestImage else { return nil }

        // Standard PNG-backed Apple ICNS types supported on macOS 10.7+.
        let targets: [(String, Int)] = [("ic07", 128), ("ic08", 256), ("ic09", 512)]
        var body = Data()
        for (ostype, pixels) in targets {
            guard let png = renderSquarePNG(from: sourceImage, pixels: pixels) else { continue }
            body.append(contentsOf: ostype.utf8)
            var chunkLength = UInt32(8 + png.count).bigEndian
            withUnsafeBytes(of: &chunkLength) { body.append(contentsOf: $0) }
            body.append(png)
        }
        guard !body.isEmpty else { return nil }

        var icns = Data("icns".utf8)
        var totalLength = UInt32(8 + body.count).bigEndian
        withUnsafeBytes(of: &totalLength) { icns.append(contentsOf: $0) }
        icns.append(body)
        return icns
    }

    private static func renderSquarePNG(from image: CGImage, pixels: Int) -> Data? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: colorSpace, bitmapInfo: bitmapInfo) else { return nil }
        ctx.interpolationQuality = .high
        let side = CGFloat(pixels)
        let inset = side * 0.06
        let maxDim = side - inset * 2
        let aspect = CGFloat(image.width) / max(1, CGFloat(image.height))
        let drawWidth = aspect >= 1 ? maxDim : maxDim * aspect
        let drawHeight = aspect >= 1 ? maxDim / aspect : maxDim
        let rect = CGRect(x: (side - drawWidth) / 2, y: (side - drawHeight) / 2, width: drawWidth, height: drawHeight)
        ctx.draw(image, in: rect)
        guard let rendered = ctx.makeImage() else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, rendered, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    @discardableResult
    public static func createOrUpdate(
        profile: AppProfile,
        executable: URL?,
        porticoAppURL: URL? = nil,
        fallbackIconURL: URL? = nil,
        in directory: URL = defaultDirectory(),
        sign: Bool = true
    ) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = try bundleURL(for: profile, in: directory)

        // Never overwrite a non-Portico .app bundle.
        if fm.fileExists(atPath: destination.path), ownedProfileID(at: destination) == nil {
            throw PorticoError.message("An unrelated app already exists at \(destination.lastPathComponent). Rename the profile or move that app first.")
        }

        let staging = directory.appendingPathComponent(".portico-shortcut-\(UUID().uuidString).app")
        defer { try? fm.removeItem(at: staging) }

        let macOSDir = staging.appendingPathComponent("Contents/MacOS")
        let resourcesDir = staging.appendingPathComponent("Contents/Resources")
        try fm.createDirectory(at: macOSDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: resourcesDir, withIntermediateDirectories: true)

        let launchURL = PorticoLaunchURL.url(for: profile.id).absoluteString
        let preferredPortico = porticoAppURL?.pathExtension.lowercased() == "app" ? porticoAppURL!.path : "/Applications/Portico.app"
        let escapedPortico = preferredPortico.replacingOccurrences(of: "'", with: "'\\''")
        let script = """
        #!/bin/sh
        set -eu
        URL='\(launchURL)'
        if [ -d '/Applications/Portico.app' ]; then
          exec /usr/bin/open -a '/Applications/Portico.app' "$URL"
        fi
        if [ -d '\(escapedPortico)' ]; then
          exec /usr/bin/open -a '\(escapedPortico)' "$URL"
        fi
        exec /usr/bin/open "$URL"
        """
        let launcherFile = macOSDir.appendingPathComponent("launch")
        try Data(script.utf8).write(to: launcherFile, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launcherFile.path)

        let iconDestination = resourcesDir.appendingPathComponent("AppIcon.icns")
        if let executable, let icoData = WindowsIcon.load(executable: executable), let icns = createICNS(from: icoData) {
            try icns.write(to: iconDestination, options: .atomic)
        } else if let fallbackIconURL, fm.fileExists(atPath: fallbackIconURL.path) {
            try fm.copyItem(at: fallbackIconURL, to: iconDestination)
        }

        let plist: [String: Any] = [
            "CFBundleDisplayName": profile.name,
            "CFBundleExecutable": "launch",
            "CFBundleIconFile": "AppIcon",
            "CFBundleIdentifier": "local.portico.shortcut.\(profile.id.uuidString.lowercased())",
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": profile.name,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "LSUIElement": true,
            profileIDKey: profile.id.uuidString,
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: staging.appendingPathComponent("Contents/Info.plist"), options: .atomic)

        if sign {
            let signProcess = Process()
            signProcess.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            signProcess.arguments = ["--force", "--sign", "-", staging.path]
            signProcess.standardOutput = FileHandle.nullDevice
            signProcess.standardError = FileHandle.nullDevice
            try signProcess.run()
            signProcess.waitUntilExit()
            guard signProcess.terminationStatus == 0 else {
                throw PorticoError.message("Could not sign the shortcut app bundle.")
            }
        }

        // Remove any previous shortcut for this same profile (e.g., if renamed).
        if let old = existingShortcutURL(for: profile.id, in: directory), old.standardizedFileURL != destination.standardizedFileURL {
            try? fm.removeItem(at: old)
        }
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.moveItem(at: staging, to: destination)
        try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: destination.path)
        return destination
    }

    public static func remove(for profileID: UUID, in directory: URL = defaultDirectory()) {
        guard let existing = existingShortcutURL(for: profileID, in: directory) else { return }
        try? FileManager.default.removeItem(at: existing)
    }

    /// Adds a Portico shortcut .app to the macOS Dock if not already present. Returns true if added, false if already in Dock.
    @discardableResult
    public static func addToDock(bundleURL: URL) throws -> Bool {
        let resolved = bundleURL.resolvingSymlinksInPath().standardizedFileURL
        guard FileManager.default.fileExists(atPath: resolved.path),
              resolved.pathExtension.lowercased() == "app" else {
            throw PorticoError.message("Shortcut app bundle could not be found.")
        }

        let dockPlist = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.apple.dock.plist")
        if let data = try? Data(contentsOf: dockPlist),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
           let apps = plist["persistent-apps"] as? [[String: Any]] {
            let targetString = resolved.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            for item in apps {
                if let tile = item["tile-data"] as? [String: Any],
                   let fileData = tile["file-data"] as? [String: Any],
                   let urlString = fileData["_CFURLString"] as? String {
                    let normalized = urlString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    if normalized == targetString || normalized == resolved.path {
                        return false
                    }
                }
            }
        }

        let tileXML = "<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>\(xmlEscaped(resolved.path))</string><key>_CFURLStringType</key><integer>0</integer></dict></dict></dict>"
        let addProcess = Process()
        addProcess.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        addProcess.arguments = ["write", "com.apple.dock", "persistent-apps", "-array-add", tileXML]
        addProcess.standardOutput = FileHandle.nullDevice
        addProcess.standardError = FileHandle.nullDevice
        try addProcess.run()
        addProcess.waitUntilExit()
        guard addProcess.terminationStatus == 0 else {
            throw PorticoError.message("Could not update the Dock configuration.")
        }

        let restartDock = Process()
        restartDock.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        restartDock.arguments = ["Dock"]
        restartDock.standardOutput = FileHandle.nullDevice
        restartDock.standardError = FileHandle.nullDevice
        try? restartDock.run()
        restartDock.waitUntilExit()
        return true
    }

    private static func xmlEscaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
