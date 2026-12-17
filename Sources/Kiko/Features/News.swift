import AppKit
import AVFoundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// One update Kiko brings you: an agent session or another app's notification.
struct NewsItem: Identifiable {
    let id = UUID()
    let source: String          // "Claude Code", "WhatsApp"…
    let detail: String?         // project name, or the sender / title
    let text: String            // the full text
    var short: String           // what she says
    let needsYou: Bool
    let fromAgent: Bool
    let date = Date()

    /// "Claude Code · kiko: fixed the notch" / "WhatsApp · Sam: see you at 6"
    var line: String {
        let who = detail.map { "\(source) · \($0)" } ?? source
        return "\(who): \(short)"
    }
}

/// Everything Kiko has told you since she started, and what you haven't seen yet. In memory only.
final class KikoNews: ObservableObject {
    static let shared = KikoNews()
    @Published private(set) var recent: [NewsItem] = []
    @Published private(set) var unread: [NewsItem] = []

    func add(_ item: NewsItem) {
        recent.insert(item, at: 0)
        if recent.count > 30 { recent.removeLast(recent.count - 30) }
        unread.append(item)
    }

    func markRead() { unread.removeAll() }
}

/// Shortens updates into one line a red panda can say.
enum Summarizer {
    /// Calls back on the main queue.
    static func short(_ text: String, from source: String, done: @escaping (String) -> Void) {
        let quick = clip(clean(text), 110)
        guard KikoUpdates.summaries else { done(quick); return }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            ask("In at most 14 words, say what this update from \(source) is about:\n\n\(clean(text).prefix(2500))",
                fallback: quick, done: done)
            return
        }
        #endif
        done(firstSentence(quick))
    }

    /// One sentence for several updates at once.
    static func recap(_ items: [NewsItem], done: @escaping (String) -> Void) {
        let quick = items.count == 1 ? items[0].line
            : "\(items.count) updates: " + items.prefix(3).map { "\($0.source) – \(clip($0.short, 40))" }.joined(separator: " · ")
        guard KikoUpdates.summaries, items.count > 1 else { done(quick); return }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let list = items.prefix(8).map { "- \($0.source)\($0.detail.map { " (\($0))" } ?? ""): \(clip($0.text, 300))" }.joined(separator: "\n")
            ask("Sum up these \(items.count) updates in one friendly sentence of at most 25 words:\n\(list)", fallback: quick, done: done)
            return
        }
        #endif
        done(quick)
    }

    #if canImport(FoundationModels)
    @available(macOS 26.0, *)
    private static func ask(_ prompt: String, fallback: String, done: @escaping (String) -> Void) {
        guard case .available = SystemLanguageModel.default.availability else { done(firstSentence(fallback)); return }
        Task {
            var answer = fallback
            do {
                let session = LanguageModelSession(instructions: "You help a cute desktop red panda pass on news. Reply with only the sentence: plain words, no quotes, no lists.")
                let r = try await session.respond(to: prompt)
                let c = clean(r.content)
                if !c.isEmpty { answer = clip(c, 160) }
            } catch {}
            let result = answer
            DispatchQueue.main.async { done(result) }
        }
    }
    #endif

    /// Plain text: no markdown, no code, one line.
    static func clean(_ s: String) -> String {
        var t = s
        if let r = try? NSRegularExpression(pattern: "```[\\s\\S]*?```") {
            t = r.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: " ")
        }
        for junk in ["**", "__", "`", "##", "#"] { t = t.replacingOccurrences(of: junk, with: "") }
        t = t.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "^[-*•] ", with: "", options: .regularExpression) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        return t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    static func clip(_ s: String, _ n: Int) -> String { s.count > n ? String(s.prefix(n - 1)).trimmingCharacters(in: .whitespaces) + "…" : s }

    private static func firstSentence(_ s: String) -> String {
        if let r = s.range(of: #"[.!?](\s|$)"#, options: .regularExpression), s.distance(from: s.startIndex, to: r.lowerBound) > 12 {
            return String(s[..<r.upperBound]).trimmingCharacters(in: .whitespaces)
        }
        return s
    }
}

/// Reads updates out loud with the chosen Mac voice.
final class KikoVoice {
    static let shared = KikoVoice()
    private let synth = AVSpeechSynthesizer()

    /// English voices first, best quality first.
    static var voices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { ($0.quality.rawValue, $0.name) > ($1.quality.rawValue, $1.name) }
    }

    /// What the voice should read: no emoji (it would say "tanabata tree" for 🎋), no symbols.
    static func speakable(_ text: String) -> String {
        var out = ""
        for ch in text {
            let emoji = ch.unicodeScalars.contains { $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x238C) }
                || ch.unicodeScalars.contains { $0.value == 0xFE0F || $0.value == 0x200D }
            if !emoji { out.append(ch) }
        }
        return out.replacingOccurrences(of: "·", with: ",")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " ,", with: ",")
            .trimmingCharacters(in: .whitespaces)
    }

    func say(_ text: String) {
        if synth.isSpeaking { synth.stopSpeaking(at: .word) }
        let u = AVSpeechUtterance(string: Self.speakable(text))
        if !KikoUpdates.voice.isEmpty, let v = AVSpeechSynthesisVoice(identifier: KikoUpdates.voice) { u.voice = v }
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        u.volume = Float(max(0.5, KikoUpdates.volume + 0.3))
        synth.speak(u)
    }
}
