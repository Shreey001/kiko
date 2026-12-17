import AppKit

/// The little card at the top of Kiko's menu: her name, her mood, and three
/// bars for how full, happy and rested she is (plus the battery on laptops).
final class StatusCardView: NSView {
    private let mood: String
    private let full: Double
    private let joy: Double
    private let energy: Double
    private let battery: String?
    private let picture: NSImage?

    init(pet: Pet, mood: String) {
        let s = pet.stats
        self.mood = mood
        full = max(0, min(100, 100 - s.hunger))
        joy = max(0, min(100, s.joy))
        energy = max(0, min(100, s.energy))
        let p = pet.power
        let asleep = pet.mode == .sleep || pet.mode == .branch
        picture = Sprites.picture(asleep ? "scene_sleep" : (pet.tooTired ? "scene_apple" : "scene_sit"))
        battery = p.hasBattery ? (p.charging ? "Charging · \(p.percent)%" : "Battery · \(p.percent)%") : nil
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: battery == nil ? 66 : 80))
        // Sounds on/off, right on the card.
        soundButton.isBordered = false
        soundButton.bezelStyle = .regularSquare
        soundButton.imagePosition = .imageOnly
        soundButton.contentTintColor = .secondaryLabelColor
        soundButton.target = self
        soundButton.action = #selector(toggleSound)
        soundButton.frame = NSRect(x: bounds.maxX - 14 - 22, y: bounds.maxY - 31, width: 22, height: 20)
        soundButton.autoresizingMask = [.minXMargin, .minYMargin]
        addSubview(soundButton)
        refreshSoundButton()
    }

    private let soundButton = NSButton()

    private func refreshSoundButton() {
        let on = KikoUpdates.sounds
        soundButton.image = NSImage(systemSymbolName: on ? "speaker.wave.2.fill" : "speaker.slash.fill",
                                    accessibilityDescription: on ? "Sounds on" : "Sounds off")
        soundButton.toolTip = on ? "Sounds on (⌥⌘M)" : "Sounds off (⌥⌘M)"
        soundButton.contentTintColor = on ? KikoTheme.terracotta : .secondaryLabelColor
    }

    @objc private func toggleSound() {
        KikoUpdates.sounds.toggle()
        if KikoUpdates.sounds { SoundBoard.shared.play(.chirp) } else { SoundBoard.shared.stopAll() }
        NotificationCenter.default.post(name: .kikoSoundsChanged, object: nil)
        refreshSoundButton()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        let inset: CGFloat = 14
        let box = bounds.insetBy(dx: 8, dy: 4)
        let bg = NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9)
        NSColor.labelColor.withAlphaComponent(0.05).setFill()
        bg.fill()

        // Kiko's picture on the left; everything else sits to its right.
        var left = inset + 4
        if let pic = picture {
            let side = box.height - 10
            let scale = min(side / max(1, pic.size.width), side / max(1, pic.size.height))
            let w = pic.size.width * scale, h = pic.size.height * scale
            let r = NSRect(x: box.minX + 6 + (side - w) / 2, y: box.minY + 5 + (side - h) / 2, width: w, height: h)
            pic.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
            left = box.minX + 6 + side + 8
        }

        // Name, then mood on the right.
        let top = bounds.maxY - 28
        draw("Kiko", at: NSPoint(x: left, y: top), font: .systemFont(ofSize: 13, weight: .bold), color: .labelColor)
        let moodAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                                                        .foregroundColor: KikoTheme.terracotta]
        let mw = (mood as NSString).size(withAttributes: moodAttrs).width
        (mood as NSString).draw(at: NSPoint(x: bounds.maxX - inset - 4 - 26 - mw, y: top + 1), withAttributes: moodAttrs)

        // Three bars, side by side.
        let bars: [(String, Double, NSColor)] = [("Full", full, KikoTheme.bamboo),
                                                 ("Joy", joy, KikoTheme.gold),
                                                 ("Energy", energy, KikoTheme.terracotta)]
        let gap: CGFloat = 10
        let w = (bounds.maxX - inset - 4 - left - gap * 2) / 3
        let labelY = top - 20
        for (i, bar) in bars.enumerated() {
            let x = left + CGFloat(i) * (w + gap)
            draw(bar.0, at: NSPoint(x: x, y: labelY), font: .systemFont(ofSize: 10.5), color: .secondaryLabelColor)
            let track = NSRect(x: x, y: labelY - 8, width: w, height: 4)
            NSColor.labelColor.withAlphaComponent(0.12).setFill()
            NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
            var fill = track
            fill.size.width = max(4, w * CGFloat(bar.1 / 100))
            bar.2.setFill()
            NSBezierPath(roundedRect: fill, xRadius: 2, yRadius: 2).fill()
        }

        if let battery = battery {
            draw(battery, at: NSPoint(x: left, y: labelY - 26), font: .systemFont(ofSize: 10.5), color: .tertiaryLabelColor)
        }
    }

    private func draw(_ s: String, at p: NSPoint, font: NSFont, color: NSColor) {
        (s as NSString).draw(at: p, withAttributes: [.font: font, .foregroundColor: color])
    }
}

/// Two buttons side by side under the status card: "Kiko Home" and "Her day".
final class MenuButtonRow: NSView {
    private let actions: [() -> Void]

    init(_ buttons: [(title: String, icon: NSImage?, action: () -> Void)]) {
        actions = buttons.map { $0.action }
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: 38))
        let gap: CGFloat = 8, side: CGFloat = 14
        let w = (bounds.width - side * 2 - gap * CGFloat(buttons.count - 1)) / CGFloat(buttons.count)
        for (i, b) in buttons.enumerated() {
            let button = MenuPillButton(frame: NSRect(x: side + CGFloat(i) * (w + gap), y: 4, width: w, height: 30))
            button.title = b.title
            button.image = b.icon
            button.tag = i
            button.target = self
            button.action = #selector(pressed(_:))
            addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    @objc private func pressed(_ sender: NSButton) {
        // Close the menu first, then open the window.
        enclosingMenuItem?.menu?.cancelTracking()
        let run = actions[sender.tag]
        DispatchQueue.main.async { run() }
    }
}

/// A soft rounded button for use inside a menu, highlighted on hover.
final class MenuPillButton: NSButton {
    private var hovering = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        imagePosition = .imageLeading
        imageHugsTitle = true
        font = .systemFont(ofSize: 12.5, weight: .medium)
        contentTintColor = .labelColor
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
        NSColor.labelColor.withAlphaComponent(hovering ? 0.12 : 0.06).setFill()
        path.fill()
        super.draw(dirtyRect)
    }
}
