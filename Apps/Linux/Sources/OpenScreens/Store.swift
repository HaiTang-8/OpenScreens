import Foundation

/// What the app keeps between launches, in `~/.config/OpenScreens`: the
/// computers connected to, without their passwords, and the certificates
/// they presented.
struct Settings: Codable {
    struct Computer: Codable, Equatable {
        var address: String
        var username: String
        var sharesClipboard = false
    }

    /// Most recent first.
    var computers: [Computer] = []
    /// The SHA-256 of each server's certificate, by `host:port`.
    var knownHosts: [String: String] = [:]
}

enum Store {
    static var directory: URL {
        let environment = ProcessInfo.processInfo.environment
        let base = environment["XDG_CONFIG_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base.appendingPathComponent("OpenScreens")
    }

    private static var file: URL { directory.appendingPathComponent("settings.json") }

    static func load() -> Settings {
        guard let data = try? Data(contentsOf: file),
              let settings = try? JSONDecoder().decode(Settings.self, from: data) else { return Settings() }
        return settings
    }

    static func save(_ settings: Settings) {
        try? FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(settings) else { return }
        try? data.write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    static func remember(_ computer: Settings.Computer) {
        var settings = load()
        settings.computers.removeAll { $0.address.lowercased() == computer.address.lowercased() }
        settings.computers.insert(computer, at: 0)
        settings.computers = Array(settings.computers.prefix(20))
        save(settings)
    }
}

/// A computer's address as typed: `host`, `host:port`, `[v6]` or `[v6]:port`.
struct Address: Equatable {
    var host: String
    var port: Int

    init?(_ text: String, defaultPort: Int) {
        var text = text.trimmingCharacters(in: .whitespaces)
        if text.lowercased().hasPrefix("rdp://") { text.removeFirst(6) }
        while text.hasSuffix("/") { text.removeLast() }
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("[") {
            guard let close = text.firstIndex(of: "]") else { return nil }
            host = String(text[text.index(after: text.startIndex)..<close])
            let rest = text[text.index(after: close)...]
            if rest.isEmpty {
                port = defaultPort
            } else if rest.hasPrefix(":"), let number = Int(rest.dropFirst()), (1...65535).contains(number) {
                port = number
            } else {
                return nil
            }
        } else if text.filter({ $0 == ":" }).count == 1, let colon = text.firstIndex(of: ":") {
            host = String(text[..<colon])
            guard let number = Int(text[text.index(after: colon)...]), (1...65535).contains(number) else { return nil }
            port = number
        } else {
            host = text
            port = defaultPort
        }
        guard !host.isEmpty else { return nil }
    }
}
