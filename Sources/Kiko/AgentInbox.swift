import Foundation

/// Coding agents tell Kiko things by appending lines to ~/.kiko/inbox:
///   done|Claude finished the login fix
///   needs|Claude needs your OK
/// Kiko reads the file, then empties it.
struct AgentInbox {
    static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".kiko")
    static let file = folder.appendingPathComponent("inbox")

    static func prepare() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) {
            _ = FileManager.default.createFile(atPath: file.path, contents: Data())
        }
    }

    /// Returns new events, oldest first.
    static func poll() -> [(kind: String, message: String)] {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
              let size = attrs[.size] as? NSNumber, size.intValue > 0,
              let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        try? Data().write(to: file)
        return text.split(separator: "\n").compactMap { line -> (kind: String, message: String)? in
            let parts = line.split(separator: "|", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            guard let kind = parts.first, !kind.isEmpty else { return nil }
            let msg = parts.count > 1 && !parts[1].isEmpty ? parts[1] : (kind == "needs" ? "your agent needs you!" : "your agent is done ✨")
            return (kind, String(msg.prefix(90)))
        }
    }

    static let claudeHooks = """
    "hooks": {
      "Stop": [{ "hooks": [{ "type": "command", "command": "echo 'done|Claude Code is done 🎋' >> ~/.kiko/inbox" }] }],
      "Notification": [{ "hooks": [{ "type": "command", "command": "echo 'needs|Claude Code needs you!' >> ~/.kiko/inbox" }] }]
    }
    """
}
