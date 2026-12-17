import Foundation

/// The coding agents Kiko can connect to with one click.
enum AgentKind: String, CaseIterable, Identifiable {
    case claude = "Claude Code", gemini = "Gemini CLI", codex = "Codex"
    var id: String { rawValue }

    var tag: String {
        switch self {
        case .claude: return "claude"
        case .gemini: return "gemini"
        case .codex: return "codex"
        }
    }

    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    /// The agent's own folder; if it exists, the agent is on this Mac.
    var folder: URL {
        switch self {
        case .claude: return Self.home.appendingPathComponent(".claude")
        case .gemini: return Self.home.appendingPathComponent(".gemini")
        case .codex: return Self.home.appendingPathComponent(".codex")
        }
    }

    var configFile: URL {
        switch self {
        case .claude: return folder.appendingPathComponent("settings.json")
        case .gemini: return folder.appendingPathComponent("settings.json")
        case .codex: return folder.appendingPathComponent("config.toml")
        }
    }

    var blurb: String {
        switch self {
        case .claude: return "Done and waiting for your OK, in Terminal, VS Code and other editors."
        case .gemini: return "Done and waiting for your OK, in Gemini CLI."
        case .codex: return "Done, in Codex CLI."
        }
    }
}

/// One thing an agent reported.
struct AgentEvent {
    let agent: AgentKind
    let needsYou: Bool
    let project: String?
    let text: String
}

enum AgentConnectError: LocalizedError {
    case unreadable(String), notifyTaken
    var errorDescription: String? {
        switch self {
        case .unreadable(let f): return "Kiko couldn't read \(f), so she left it alone."
        case .notifyTaken: return "Codex already has a notify command. Kiko left it alone."
        }
    }
}

/// Adds Kiko's hook to each agent's settings, and reads what the hooks report.
///
/// The hooks only write the agent's own JSON report into ~/.kiko/events on this Mac.
/// Kiko reads it there; nothing goes over the network and the agents are never slowed down.
enum AgentConnect {
    static let events = AgentInbox.folder.appendingPathComponent("events")
    private static let marker = ".kiko/events"
    private static let fm = FileManager.default

    static func isInstalled(_ a: AgentKind) -> Bool { fm.fileExists(atPath: a.folder.path) }

    static func isConnected(_ a: AgentKind) -> Bool {
        guard let text = try? String(contentsOf: a.configFile, encoding: .utf8) else { return false }
        return text.contains(marker)
    }

    /// Shell command that saves the hook's stdin report as a file Kiko picks up.
    private static func saveStdin(_ agent: String, _ event: String) -> String {
        "mkdir -p \"$HOME/.kiko/events\" && t=\"$HOME/.kiko/events/.\(agent)-$$\" && cat > \"$t\" && " +
        "mv \"$t\" \"$HOME/.kiko/events/\(agent)-\(event)-$(date +%s)-$$.json\""
    }

    // MARK: connect / disconnect

    static func connect(_ a: AgentKind) throws {
        try fm.createDirectory(at: events, withIntermediateDirectories: true)
        switch a {
        case .claude:
            try editJSON(a.configFile) { root in
                var hooks = root["hooks"] as? [String: Any] ?? [:]
                hooks = stripped(hooks)
                append(&hooks, "Stop", ["hooks": [["type": "command", "command": saveStdin("claude", "done")]]])
                append(&hooks, "Notification", ["hooks": [["type": "command", "command": saveStdin("claude", "needs")]]])
                root["hooks"] = hooks
            }
        case .gemini:
            try editJSON(a.configFile) { root in
                var hooks = root["hooks"] as? [String: Any] ?? [:]
                hooks = stripped(hooks)
                // Gemini wants JSON on stdout from every hook.
                append(&hooks, "AfterAgent", ["matcher": "*", "hooks": [["name": "kiko", "type": "command", "timeout": 5000,
                                                                             "command": saveStdin("gemini", "done") + " ; echo '{}'"]]])
                append(&hooks, "Notification", ["matcher": "*", "hooks": [["name": "kiko-needs", "type": "command", "timeout": 5000,
                                                                               "command": saveStdin("gemini", "needs") + " ; echo '{}'"]]])
                root["hooks"] = hooks
                if root["hooksConfig"] == nil { root["hooksConfig"] = ["enabled": true] }
            }
        case .codex:
            var text = (try? String(contentsOf: a.configFile, encoding: .utf8)) ?? ""
            var lines = text.components(separatedBy: "\n")
            lines.removeAll { $0.hasPrefix("notify") && $0.contains(marker) }
            if lines.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("notify") }) { throw AgentConnectError.notifyTaken }
            let cmd = "mkdir -p \\\"$HOME/.kiko/events\\\" && printf '%s' \\\"$1\\\" > \\\"$HOME/.kiko/events/codex-done-$(date +%s)-$$.json\\\""
            // Top-level keys must come before the first [table].
            lines.insert("notify = [\"sh\", \"-c\", \"\(cmd)\", \"kiko\"]", at: 0)
            text = lines.joined(separator: "\n")
            try backup(a.configFile)
            try fm.createDirectory(at: a.folder, withIntermediateDirectories: true)
            try text.write(to: a.configFile, atomically: true, encoding: .utf8)
        }
    }

    static func disconnect(_ a: AgentKind) throws {
        switch a {
        case .claude, .gemini:
            try editJSON(a.configFile) { root in
                let hooks = stripped(root["hooks"] as? [String: Any] ?? [:])
                if hooks.isEmpty { root.removeValue(forKey: "hooks") } else { root["hooks"] = hooks }
            }
        case .codex:
            guard let text = try? String(contentsOf: a.configFile, encoding: .utf8) else { return }
            let lines = text.components(separatedBy: "\n").filter { !($0.hasPrefix("notify") && $0.contains(marker)) }
            try lines.joined(separator: "\n").write(to: a.configFile, atomically: true, encoding: .utf8)
        }
    }

    /// Removes Kiko's hooks (new ones and the old copy-paste ~/.kiko/inbox ones) so nothing fires twice.
    private static func stripped(_ hooks: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { out[event] = value; continue }
            let kept = groups.compactMap { group -> [String: Any]? in
                guard let inner = group["hooks"] as? [[String: Any]] else { return group }
                let left = inner.filter {
                    let c = $0["command"] as? String ?? ""
                    return !(c.contains(marker) || c.contains(".kiko/inbox"))
                }
                if left.isEmpty { return nil }
                var g = group; g["hooks"] = left; return g
            }
            if !kept.isEmpty { out[event] = kept }
        }
        return out
    }

    private static func append(_ hooks: inout [String: Any], _ event: String, _ group: [String: Any]) {
        var list = hooks[event] as? [[String: Any]] ?? []
        list.append(group)
        hooks[event] = list
    }

    private static func editJSON(_ url: URL, _ change: (inout [String: Any]) -> Void) throws {
        var root: [String: Any] = [:]
        if let data = try? Data(contentsOf: url), !data.isEmpty {
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw AgentConnectError.unreadable(url.lastPathComponent)
            }
            root = obj
        }
        change(&root)
        try backup(url)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .withoutEscapingSlashes])
        try data.write(to: url, options: .atomic)
    }

    /// Keeps the user's original file once, before Kiko first changes it.
    private static func backup(_ url: URL) throws {
        let copy = url.appendingPathExtension("kiko-backup")
        if fm.fileExists(atPath: url.path), !fm.fileExists(atPath: copy.path) {
            try fm.copyItem(at: url, to: copy)
        }
    }

    // MARK: reading reports

    /// New reports from the hooks, oldest first. Each file is read once, then deleted.
    static func poll() -> [AgentEvent] {
        guard let files = try? fm.contentsOfDirectory(at: events, includingPropertiesForKeys: [.contentModificationDateKey]) else { return [] }
        var out: [(Date, AgentEvent)] = []
        for f in files where f.pathExtension == "json" && !f.lastPathComponent.hasPrefix(".") {
            let date = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            if Date().timeIntervalSince(date) < 0.4 { continue }          // still being written
            defer { try? fm.removeItem(at: f) }
            let parts = f.deletingPathExtension().lastPathComponent.split(separator: "-")
            guard parts.count >= 2, let agent = AgentKind.allCases.first(where: { $0.tag == parts[0] }),
                  let data = try? Data(contentsOf: f),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            let needs = parts[1] == "needs"
            if needs, let type = json["notification_type"] as? String, type == "idle_prompt" { continue }  // already told at Stop
            let text: String
            if needs {
                text = (json["message"] as? String) ?? "\(agent.rawValue) needs you"
            } else {
                text = (json["last_assistant_message"] as? String)
                    ?? (json["prompt_response"] as? String)
                    ?? (json["last-assistant-message"] as? String)
                    ?? "\(agent.rawValue) is done"
            }
            let cwd = json["cwd"] as? String
            let project = cwd.map { URL(fileURLWithPath: $0).lastPathComponent }
            out.append((date, AgentEvent(agent: agent, needsYou: needs, project: project, text: text)))
        }
        return out.sorted { $0.0 < $1.0 }.map { $0.1 }
    }
}
