import AppKit

/// A laser pointer toy: a glowing red dot darts around the screen and Kiko chases it.
/// The dot mostly wanders on its own, but follows your mouse when you move it,
/// so you can lead her around. It blinks away whenever she pounces on it.
final class LaserGame {
    private let window: NSPanel
    private let view = LaserView(frame: .zero)
    private var area = CGRect.zero
    private var unit: CGFloat = 130
    private(set) var running = false
    /// The dot, in the overlay view's coordinates.
    private(set) var point = CGPoint.zero
    private var target = CGPoint.zero
    private var trail: [CGPoint] = []
    private var startedAt: TimeInterval = 0
    private var nextWander: TimeInterval = 0
    private var lastMouse = CGPoint.zero
    private var mouseUntil: TimeInterval = 0
    private var catchReadyAt: TimeInterval = 0
    private var hiddenUntil: TimeInterval = 0

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var timeLimit: Double { 45 }

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true          // the dot never steals a click
        window.contentView = view
    }

    /// The dot in screen coordinates.
    var screenPoint: CGPoint { CGPoint(x: area.minX + point.x, y: area.minY + point.y) }

    /// True after playing for a while: the laser "runs out".
    var finished: Bool { running && now - startedAt > timeLimit }

    func start(area: CGRect, unit: CGFloat, near foot: CGPoint) {
        self.area = area
        self.unit = unit
        window.setFrame(area, display: true)
        view.frame = NSRect(origin: .zero, size: area.size)
        view.unit = unit
        view.dotHidden = false

        point = clamped(CGPoint(x: foot.x - area.minX + unit * 0.8,
                                y: foot.y - area.minY + unit * 1.4))
        target = point
        trail = [point]
        lastMouse = NSEvent.mouseLocation
        startedAt = now
        nextWander = startedAt + .random(in: 0.7...1.4)
        mouseUntil = 0
        catchReadyAt = startedAt
        hiddenUntil = 0
        running = true
        view.point = point
        view.trail = trail
        view.needsDisplay = true
        window.orderFrontRegardless()
    }

    /// Moves the dot. Call every frame while the toy is running.
    func step(_ dt: Double, kikoX: CGFloat) {
        guard running else { return }
        let t = now

        // Moving the mouse takes over the laser for a moment.
        let m = NSEvent.mouseLocation
        if hypot(m.x - lastMouse.x, m.y - lastMouse.y) > 22 {
            lastMouse = m
            mouseUntil = t + 1.4
            target = clamped(CGPoint(x: m.x - area.minX, y: m.y - area.minY))
            nextWander = t + 2.0
        } else if t > mouseUntil, t > nextWander {
            target = wanderTarget(kikoX: kikoX)
            nextWander = t + .random(in: 1.0...2.6)
        }

        let dx = target.x - point.x, dy = target.y - point.y
        let dist = hypot(dx, dy)
        if dist > 0.5 {
            let step = min(dist, 1250 * CGFloat(dt))
            point.x += dx / dist * step
            point.y += dy / dist * step
        }
        point = clamped(point)
        trail.append(point)
        if trail.count > 9 { trail.removeFirst() }

        view.dotHidden = t < hiddenUntil
        view.point = point
        view.trail = trail
        view.needsDisplay = true
    }

    /// If Kiko's paws are on the dot, it blinks away to the far side of the screen.
    func catchIfTouching(_ kiko: CGPoint) -> Bool {
        guard running else { return false }
        let t = now
        guard t >= catchReadyAt, t >= hiddenUntil else { return false }
        let local = CGPoint(x: kiko.x - area.minX, y: kiko.y - area.minY)
        guard abs(local.x - point.x) < unit * 0.55, abs(local.y - point.y) < unit * 1.1 else { return false }

        catchReadyAt = t + 1.4
        hiddenUntil = t + 0.22
        let far = wanderTarget(kikoX: kiko.x, awayFrom: kiko.x)
        target = far
        point = far
        trail = [point]
        return true
    }

    func stop() {
        guard running else { return }
        running = false
        window.orderOut(nil)
        view.dotHidden = true
    }

    private func clamped(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, unit * 0.25), max(unit * 0.26, area.width - unit * 0.25)),
                y: min(max(p.y, unit * 0.3), max(unit * 0.31, area.height - unit * 0.2)))
    }

    private func wanderTarget(kikoX: CGFloat, awayFrom: CGFloat? = nil) -> CGPoint {
        let k = kikoX - area.minX
        var x = k + CGFloat.random(in: -unit * 5...unit * 5)
        if let away = awayFrom {
            let a = away - area.minX
            x = a + (Bool.random() ? 1 : -1) * unit * CGFloat.random(in: 4...8)
        }
        if x < unit * 0.5 || x > area.width - unit * 0.5 {
            x = CGFloat.random(in: unit * 0.5...max(unit * 0.6, area.width - unit * 0.5))
        }
        let low = unit * 0.3
        let high = min(area.height * 0.52, unit * 1.2)
        return clamped(CGPoint(x: x, y: .random(in: low...max(low + 1, high))))
    }
}

final class LaserView: NSView {
    var unit: CGFloat = 130
    var point = CGPoint.zero
    var trail: [CGPoint] = []
    var dotHidden = false
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill(using: .copy)
        guard !dotHidden else { return }

        if trail.count > 1 {
            let path = NSBezierPath()
            path.move(to: trail[0])
            for p in trail.dropFirst() { path.line(to: p) }
            path.lineWidth = 2.2
            path.lineCapStyle = .round
            NSColor(red: 1, green: 0.2, blue: 0.15, alpha: 0.18).setStroke()
            path.stroke()
        }

        let r = max(3.5, unit * 0.055)
        let glow: [(CGFloat, CGFloat)] = [(3.2, 0.10), (2.2, 0.16), (1.55, 0.28)]
        for (mult, alpha) in glow {
            NSColor(red: 1, green: 0.12, blue: 0.1, alpha: alpha).setFill()
            NSBezierPath(ovalIn: NSRect(x: point.x - r * mult, y: point.y - r * mult,
                                       width: r * mult * 2, height: r * mult * 2)).fill()
        }
        NSColor(red: 1, green: 0.16, blue: 0.12, alpha: 0.95).setFill()
        NSBezierPath(ovalIn: NSRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)).fill()
        NSColor(red: 1, green: 0.93, blue: 0.88, alpha: 0.95).setFill()
        NSBezierPath(ovalIn: NSRect(x: point.x - r * 0.35, y: point.y - r * 0.35,
                                   width: r * 0.7, height: r * 0.7)).fill()
    }
}
