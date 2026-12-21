import Foundation
import Darwin

public struct TallyGatewayIssue: Equatable, Sendable {
    public let iniPath: URL
    public let configuredHost: String
    public let configuredPort: String
    public var recommendedValue: String { "localhost:\(configuredPort)" }
}

public struct NetworkDiagnosticReport: Sendable {
    public let localhostResolves: Bool
    public let internetDNSResolves: Bool
    public let internetTCPReachable: Bool
    public let localHostName: String
    public let bareHostResolves: Bool
    public let tallyGatewayIssue: TallyGatewayIssue?

    public var summaryLines: [String] {
        var lines: [String] = []
        lines.append(internetTCPReachable
            ? "Outbound network: Reachable (Portico and Wine inherit your Mac's network directly)."
            : internetDNSResolves
                ? "Outbound network: DNS resolves, but HTTPS connection on port 443 failed. Check Wi-Fi, VPN or firewall."
                : "Outbound network: DNS lookup failed. Check your Mac's internet connection.")
        lines.append(localhostResolves
            ? "Loopback (localhost): OK."
            : "Loopback (localhost): Failed to resolve.")
        if !bareHostResolves, !localHostName.isEmpty {
            lines.append("Mac computer name (\(localHostName)): Does not resolve without .local on macOS. Local server apps configured by computer name instead of localhost may fail to connect.")
        }
        if let issue = tallyGatewayIssue {
            lines.append("Tally Gateway Server mismatch: tally.ini points to \(issue.configuredHost):\(issue.configuredPort), which cannot be resolved on this Mac. Switching it to \(issue.recommendedValue) allows Tally to reach its local Gateway Server.")
        }
        return lines
    }
}

public enum NetworkDiagnostics {
    public static func resolves(host: String) -> Bool {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        var result: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(host, nil, &hints, &result)
        if let result { freeaddrinfo(result) }
        return status == 0
    }

    public static func tcpReachable(host: String, port: UInt16, timeoutSeconds: Double = 3.0) -> Bool {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &result) == 0, let first = result else { return false }
        defer { freeaddrinfo(first) }

        var ptr: UnsafeMutablePointer<addrinfo>? = first
        while let current = ptr {
            let fd = socket(current.pointee.ai_family, current.pointee.ai_socktype, current.pointee.ai_protocol)
            if fd >= 0 {
                defer { close(fd) }
                let flags = fcntl(fd, F_GETFL, 0)
                _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
                let rc = connect(fd, current.pointee.ai_addr, current.pointee.ai_addrlen)
                if rc == 0 { return true }
                if errno == EINPROGRESS {
                    var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                    let ready = poll(&pfd, 1, Int32(timeoutSeconds * 1000))
                    if ready > 0 {
                        var soError: Int32 = 0
                        var len = socklen_t(MemoryLayout<Int32>.size)
                        if getsockopt(fd, SOL_SOCKET, SO_ERROR, &soError, &len) == 0, soError == 0 {
                            return true
                        }
                    }
                }
            }
            ptr = current.pointee.ai_next
        }
        return false
    }

    /// Reads only the `Tally Gateway Server=` line from tally.ini (if present) and flags unresolvable hostnames.
    public static func inspectTallyGateway(prefixURL: URL, hostResolver: (String) -> Bool = resolves) -> TallyGatewayIssue? {
        let candidates = [
            prefixURL.appendingPathComponent("drive_c/Program Files/TallyPrime/tally.ini"),
            prefixURL.appendingPathComponent("drive_c/Program Files (x86)/TallyPrime/tally.ini"),
        ]
        guard let iniURL = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
              let text = try? String(contentsOf: iniURL, encoding: .utf8) else { return nil }

        for rawLine in text.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix(";"), !trimmed.hasPrefix("#") else { continue }
            guard let eq = trimmed.firstIndex(of: "=") else { continue }
            let key = trimmed[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
            guard key == "tally gateway server" else { continue }
            let value = trimmed[trimmed.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty else { return nil }
            let parts = value.split(separator: ":", maxSplits: 1).map(String.init)
            let host = parts[0].trimmingCharacters(in: .whitespaces)
            let port = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : "9999"
            let lowerHost = host.lowercased()
            if ["localhost", "127.0.0.1", "::1"].contains(lowerHost) { return nil }
            if !hostResolver(host) {
                return TallyGatewayIssue(iniPath: iniURL, configuredHost: host, configuredPort: port.isEmpty ? "9999" : port)
            }
            return nil
        }
        return nil
    }

    /// Creates a timestamped backup of tally.ini and updates ONLY `Tally Gateway Server=<old>:<port>` to `localhost:<port>`.
    public static func fixTallyGatewayToLocalhost(issue: TallyGatewayIssue) throws -> URL {
        let original = try Data(contentsOf: issue.iniPath)
        let text = String(decoding: original, as: UTF8.self)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backupURL = issue.iniPath.deletingLastPathComponent()
            .appendingPathComponent("tally.ini.portico-backup-\(stamp)")
        try original.write(to: backupURL, options: .atomic)

        let lineEnding = text.contains("\r\n") ? "\r\n" : "\n"
        var changed = false
        let updatedLines = text.components(separatedBy: lineEnding).map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix(";"), !trimmed.hasPrefix("#"),
                  let eq = trimmed.firstIndex(of: "=") else { return line }
            let key = trimmed[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
            guard key == "tally gateway server" else { return line }
            changed = true
            return "Tally Gateway Server=\(issue.recommendedValue)"
        }
        guard changed else {
            throw PorticoError.message("Could not locate the Tally Gateway Server entry in tally.ini.")
        }
        let updated = updatedLines.joined(separator: lineEnding)
        try Data(updated.utf8).write(to: issue.iniPath, options: .atomic)
        return backupURL
    }

    public static func run(profile: AppProfile, store: LibraryStore) -> NetworkDiagnosticReport {
        let hostRaw = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        let bareHost = ProcessInfo.processInfo.hostName
            .replacingOccurrences(of: ".local", with: "", options: [.caseInsensitive, .anchored, .backwards])
        let localhostOK = resolves(host: "localhost")
        let internetDNS = resolves(host: "licensing.tallysolutions.com") || resolves(host: "www.tallysolutions.com")
        let internetTCP = internetDNS && (tcpReachable(host: "licensing.tallysolutions.com", port: 443) || tcpReachable(host: "www.tallysolutions.com", port: 443))
        let bareOK = bareHost.isEmpty ? true : resolves(host: bareHost)
        let gatewayIssue = inspectTallyGateway(prefixURL: store.prefixURL(for: profile))
        return NetworkDiagnosticReport(
            localhostResolves: localhostOK,
            internetDNSResolves: internetDNS,
            internetTCPReachable: internetTCP,
            localHostName: bareHost.isEmpty ? hostRaw : bareHost,
            bareHostResolves: bareOK,
            tallyGatewayIssue: gatewayIssue
        )
    }
}
