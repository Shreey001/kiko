import AppKit

/// "Kiko's day": a little card with the things she has done today, and all time.
/// It refreshes once a second while it is open.
final class StatsWindow: NSPanel {
    private let statsView: StatsView
    private var refresh: Timer?

    init(provider: @escaping () -> Stats) {
        statsView = StatsView(frame: NSRect(x: 0, y: 0, width: 420, height: 500))
        statsView.provider = provider
        super.init(contentRect: NSRect(x: 0, y: 0, width: 420, height: 500),
                   styleMask: [.titled, .closable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "Kiko's day"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        contentView = statsView
    }

    func present() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let screen = screen {
            let a = screen.visibleFrame
            setFrameOrigin(NSPoint(x: a.midX - frame.width / 2, y: a.midY - frame.height / 2 + a.height * 0.05))
        }
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        refresh?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.statsView.needsDisplay = true
        }
        RunLoop.main.add(t, forMode: .common)
        refresh = t
    }

    override func close() {
        refresh?.invalidate()
        refresh = nil
        super.close()
    }
}

final class StatsView: NSView {
    var provider: (() -> Stats)?

    private static let decimals: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f
    }()

    private static let dayIn: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let dayOut: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    private static let todayOut: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEEE, d MMMM"
        return f
    }()

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill(using: .copy)

        let s = provider?() ?? Stats()
        let c = s.today
        let card = bounds.insetBy(dx: 3, dy: 3)

        // Warm paper card.
        let paper = NSBezierPath(roundedRect: card, xRadius: 18, yRadius: 18)
        NSColor(red: 1, green: 0.985, blue: 0.96, alpha: 0.99).setFill()
        paper.fill()
        NSColor(red: 0.93, green: 0.82, blue: 0.70, alpha: 0.9).setStroke()
        paper.lineWidth = 1
        paper.stroke()

        // Header, below the close button.
        let titleY = bounds.maxY - 64
        text("Kiko's day", at: NSPoint(x: 28, y: titleY), font: .boldSystemFont(ofSize: 25),
             color: NSColor(red: 0.35, green: 0.2, blue: 0.13, alpha: 1))
        let hasToday = c.steps + c.windowVisits + c.naps + c.snacks + c.pets + c.games + c.climbs + c.dances + c.meetings + c.laserCatches + c.butterflyCatches > 0
        let subtitle = hasToday ? StatsView.todayOut.string(from: Date()) : "nothing yet today — come play! 🎋"
        text(subtitle, at: NSPoint(x: 29, y: titleY - 24), font: .systemFont(ofSize: 12.5, weight: .medium),
             color: NSColor(red: 0.52, green: 0.4, blue: 0.32, alpha: 1))

        // Divider, with Kiko sitting on it in the corner.
        let lineY = titleY - 44
        let line = NSBezierPath()
        line.move(to: NSPoint(x: 28, y: lineY))
        line.line(to: NSPoint(x: bounds.maxX - 28, y: lineY))
        line.lineWidth = 1
        NSColor(red: 0.93, green: 0.86, blue: 0.77, alpha: 0.85).setStroke()
        line.stroke()

        let spr = Sprites.get("desk_sit")
        let h: CGFloat = 64
        let w = h * spr.units.width / max(0.1, spr.units.height)
        spr.image.draw(in: NSRect(x: bounds.maxX - w - 28, y: lineY, width: w, height: h),
                       from: .zero, operation: .sourceOver, fraction: 1)

        let rows: [(String, String, String)] = [
            ("🐾", "Steps", number(c.steps)),
            ("🪟", "Window visits", number(c.windowVisits)),
            ("🎋", "Bamboo climbs", number(c.climbs)),
            ("😴", "Naps", number(c.naps)),
            ("🍎", "Snacks", number(c.snacks)),
            ("❤️", "Pets & strokes", number(c.pets)),
            ("🎮", "Games", "\(number(c.games)) · won \(number(c.gameWins))"),
            ("🔴", "Laser catches", number(c.laserCatches)),
            ("🦋", "Butterflies caught", number(c.butterflyCatches)),
            ("🎶", "Dances", number(c.dances)),
            ("🤫", "Calls", number(c.meetings)),
            ("⏱️", "Time together", duration(c.seconds))
        ]

        let rowH: CGFloat = 28
        var y = lineY - 18
        for (i, row) in rows.enumerated() {
            if i % 2 == 0 {
                NSColor(red: 0.55, green: 0.4, blue: 0.28, alpha: 0.035).setFill()
                NSBezierPath(roundedRect: NSRect(x: 18, y: y - 6, width: bounds.width - 36, height: rowH - 2),
                             xRadius: 7, yRadius: 7).fill()
            }
            text(row.0, at: NSPoint(x: 28, y: y), font: .systemFont(ofSize: 15), color: .labelColor)
            text(row.1, at: NSPoint(x: 56, y: y + 2), font: .systemFont(ofSize: 13, weight: .medium),
                 color: NSColor(red: 0.42, green: 0.3, blue: 0.23, alpha: 1))
            rightText(row.2, right: bounds.maxX - 30, y: y + 2,
                      font: .monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
                      color: NSColor(red: 0.35, green: 0.22, blue: 0.15, alpha: 1))
            y -= rowH
        }

        // Footer: lifetime highlights.
        let lifetime = s.lifetime
        let all = "all time · \(count(lifetime.steps, "step")) · \(count(lifetime.games, "game")) · \(count(lifetime.climbs, "climb"))"
        let since = "since \(dayLabel(s.firstDay))"
        let footY = y - 12
        text(all, at: NSPoint(x: 28, y: footY + 14), font: .systemFont(ofSize: 11, weight: .medium),
             color: NSColor(red: 0.53, green: 0.42, blue: 0.35, alpha: 1))
        text(since, at: NSPoint(x: 28, y: footY - 3), font: .systemFont(ofSize: 11, weight: .regular),
             color: NSColor(red: 0.62, green: 0.53, blue: 0.46, alpha: 1))
    }

    // MARK: text

    private func text(_ s: String, at p: NSPoint, font: NSFont, color: NSColor) {
        (s as NSString).draw(at: p, withAttributes: [.font: font, .foregroundColor: color])
    }

    private func rightText(_ s: String, right: CGFloat, y: CGFloat, font: NSFont, color: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let w = (s as NSString).size(withAttributes: attrs).width
        (s as NSString).draw(at: NSPoint(x: right - w, y: y), withAttributes: attrs)
    }

    private func number(_ n: Int) -> String {
        StatsView.decimals.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    private func count(_ n: Int, _ word: String) -> String {
        "\(number(n)) \(word)\(n == 1 ? "" : "s")"
    }

    private func duration(_ seconds: Double) -> String {
        let secs = Int(seconds)
        if secs <= 0 { return "—" }
        if secs < 60 { return "\(secs)s" }
        let mins = secs / 60
        if mins < 60 { return "\(mins)m" }
        return "\(mins / 60)h \(mins % 60)m"
    }

    private func dayLabel(_ key: String) -> String {
        guard let d = StatsView.dayIn.date(from: key) else { return key.isEmpty ? "today" : key }
        return StatsView.dayOut.string(from: d)
    }
}
