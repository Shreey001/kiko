import AppKit
import ApplicationServices

/// Reads other apps' notification banners (WhatsApp, Mail, Slack…) as they appear, through
/// macOS Accessibility. The text stays in memory on this Mac; nothing is saved or sent.
final class AppNotificationWatcher {
    struct Banner { let app: String; let title: String; let body: String }

    var onBanner: ((Banner) -> Void)?
    private var timer: Timer?
    private var seen: [String: Date] = [:]
    private var primed = false

    static var trusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt and opens Privacy & Security → Accessibility.
    static func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.scan() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() { timer?.invalidate(); timer = nil; primed = false }

    private func scan() {
        guard KikoUpdates.appAlerts, Self.trusted,
              let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
        else { return }
        let app = AXUIElementCreateApplication(nc.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.3)
        var banners: [Banner] = []
        for w in children(app, kAXWindowsAttribute) { collect(w, depth: 0, into: &banners) }

        let now = Date()
        seen = seen.filter { now.timeIntervalSince($0.value) < 1800 }
        let fresh = banners.filter { seen[key($0)] == nil }
        for b in banners { seen[key(b)] = now }
        // The first look after launch, or opening Notification Center itself (many at once),
        // shows old notifications: remember them without telling.
        guard primed else { primed = true; return }
        if fresh.count > 3 { return }
        for b in fresh where b.app != "Kiko" {
            var known = KikoUpdates.knownApps
            if !known.contains(b.app) { known.append(b.app); KikoUpdates.knownApps = known }
            if KikoUpdates.mutedApps.contains(b.app) { continue }
            onBanner?(b)
        }
    }

    private func key(_ b: Banner) -> String { "\(b.app)|\(b.title)|\(b.body)" }

    /// Each notification is a group whose subrole mentions "Notification" (banner or alert).
    private func collect(_ el: AXUIElement, depth: Int, into out: inout [Banner]) {
        guard depth < 12 else { return }
        let subrole = string(el, kAXSubroleAttribute) ?? ""
        if subrole.contains("Notification") && !subrole.contains("Stack") {
            if let b = banner(from: el) { out.append(b) }
            return
        }
        for c in children(el, kAXChildrenAttribute) { collect(c, depth: depth + 1, into: &out) }
    }

    private func banner(from el: AXUIElement) -> Banner? {
        var texts: [(id: String, value: String)] = []
        func walk(_ e: AXUIElement, _ d: Int) {
            guard d < 8 else { return }
            if string(e, kAXRoleAttribute) == (kAXStaticTextRole as String),
               let v = string(e, kAXValueAttribute), !v.isEmpty {
                texts.append((string(e, kAXIdentifierAttribute) ?? "", v))
            }
            for c in children(e, kAXChildrenAttribute) { walk(c, d + 1) }
        }
        walk(el, 0)
        let desc = string(el, kAXDescriptionAttribute) ?? ""
        guard !texts.isEmpty || !desc.isEmpty else { return nil }
        // The group's description usually starts with the app's name: "WhatsApp, Sam, see you at 6".
        let descParts = desc.components(separatedBy: ", ")
        let title = texts.first { $0.id == "title" }?.value ?? texts.first?.value ?? (descParts.count > 1 ? descParts[1] : "")
        var body = texts.first { $0.id == "body" }?.value
            ?? texts.filter { $0.value != title }.map { $0.value }.joined(separator: " ")
        if body.isEmpty, descParts.count > 2 { body = descParts.dropFirst(2).joined(separator: ", ") }
        var app = descParts.first ?? ""
        if app.isEmpty || app == title { app = "Notification" }
        return Banner(app: app, title: title, body: body)
    }

    private func children(_ el: AXUIElement, _ attr: String) -> [AXUIElement] {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success else { return [] }
        return v as? [AXUIElement] ?? []
    }

    private func string(_ el: AXUIElement, _ attr: String) -> String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success else { return nil }
        return v as? String
    }
}
