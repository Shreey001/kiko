import Foundation

/// Reminders Kiko delivers. Saved, so they survive a restart.
struct Reminder: Codable, Equatable {
    var id = UUID()
    var text: String
    var due: Date
}

enum Reminders {
    private static let key = "kiko.reminders"

    static var all: [Reminder] {
        get {
            guard let d = UserDefaults.standard.data(forKey: key),
                  let r = try? JSONDecoder().decode([Reminder].self, from: d) else { return [] }
            return r.sorted { $0.due < $1.due }
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    static func add(_ text: String, in minutes: Double) {
        all = all + [Reminder(text: text, due: Date().addingTimeInterval(minutes * 60))]
    }

    static func add(_ text: String, at date: Date) {
        all = all + [Reminder(text: text, due: date)]
    }

    static func cancel(_ id: UUID) { all = all.filter { $0.id != id } }

    /// Removes and returns the reminders that are due now.
    static func takeDue() -> [Reminder] {
        let now = Date()
        let list = all
        let due = list.filter { $0.due <= now }
        if !due.isEmpty { all = list.filter { $0.due > now } }
        return due
    }
}
