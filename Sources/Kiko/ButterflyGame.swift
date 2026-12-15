import AppKit
import QuartzCore

/// A butterfly toy: she flutters around your cursor (orbiting it, never quite
/// landing on it) and wanders on her own when the mouse is still. Kiko stalks
/// her along her ledge and pounces with a hop; the butterfly darts away.
final class ButterflyGame {
    private let window: NSPanel
    private let view = ButterflyView(frame: .zero)
    private var area = CGRect.zero
    private var unit: CGFloat = 130
    private(set) var running = false
    /// Logical position (overlay coordinates, before the flutter offset).
    private var point = CGPoint.zero
    /// Position actually drawn (logical + flutter wobble).
    private var display = CGPoint.zero
    private var target = CGPoint.zero
    private var vel = CGVector.zero
    private var heading: CGFloat = 0
    private var startedAt: TimeInterval = 0
    private var nextWander: TimeInterval = 0
    private var lastMouse = CGPoint.zero
    private var mouseUntil: TimeInterval = 0
    private var escapeUntil: TimeInterval = 0
    private var catchReadyAt: TimeInterval = 0

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var timeLimit: Double { 60 }

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true          // the butterfly never steals a click
        window.contentView = view
    }

    /// The butterfly's drawn position in screen coordinates.
    var screenPoint: CGPoint { CGPoint(x: area.minX + display.x, y: area.minY + display.y) }

    /// True after playing for a while: the butterfly flutters off.
    var finished: Bool { running && now - startedAt > timeLimit }

    func start(area: CGRect, unit: CGFloat, near foot: CGPoint) {
        self.area = area
        self.unit = unit
        window.setFrame(area, display: true)
        view.frame = NSRect(origin: .zero, size: area.size)
        view.unit = unit

        point = clamped(CGPoint(x: foot.x - area.minX + unit * 1.1,
                                y: foot.y - area.minY + unit * 1.5))
        display = point
        target = point
        vel = .zero
        heading = 0.6
        lastMouse = NSEvent.mouseLocation
        startedAt = now
        nextWander = startedAt + .random(in: 1.2...2.2)
        mouseUntil = 0
        escapeUntil = 0
        catchReadyAt = startedAt
        running = true
        view.point = display
        view.heading = heading
        view.needsDisplay = true
        window.orderFrontRegardless()
    }

    /// Moves the butterfly. Call every frame while the toy is running.
    func step(_ dt: Double, kiko: CGPoint) {
        guard running else { return }
        let t = now

        // A moving cursor becomes her flower: orbit around it, never land on it.
        let m = NSEvent.mouseLocation
        if hypot(m.x - lastMouse.x, m.y - lastMouse.y) > 18 {
            lastMouse = m
            mouseUntil = t + 1.4
            nextWander = t + 2.2
        }
        if t < mouseUntil {
            let orbit = CGPoint(x: CGFloat(cos(t * 1.9)) * unit * 0.85,
                                y: CGFloat(sin(t * 2.6)) * unit * 0.5 + unit * 0.8)
            target = clamped(CGPoint(x: m.x - area.minX + orbit.x,
                                     y: m.y - area.minY + orbit.y))
        } else if t > nextWander {
            target = wanderTarget(kiko: kiko)
            nextWander = t + .random(in: 1.4...2.8)
        }

        // Smooth steering toward the target, with a speed burst while escaping.
        let dx = target.x - point.x, dy = target.y - point.y
        let dist = hypot(dx, dy)
        let escaping = t < escapeUntil
        let maxSpeed: CGFloat = escaping ? 640 : 430
        var desired = CGVector.zero
        if dist > 0.5 {
            let s = min(maxSpeed, dist * 3.2) / dist
            desired = CGVector(dx: dx * s, dy: dy * s)
        }
        let accel: CGFloat = escaping ? 2400 : 1100
        let limit = accel * CGFloat(dt)
        vel.dx += min(limit, max(-limit, desired.dx - vel.dx))
        vel.dy += min(limit, max(-limit, desired.dy - vel.dy))
        point.x += vel.dx * CGFloat(dt)
        point.y += vel.dy * CGFloat(dt)
        point = clamped(point)
        if hypot(vel.dx, vel.dy) > 25 { heading = atan2(vel.dy, vel.dx) }

        // The flutter: wings/wobble offset on top of the smooth path.
        let flutter = CGPoint(x: CGFloat(sin(t * 5.7)) * unit * 0.06,
                              y: CGFloat(sin(t * 8.9)) * unit * 0.09)
        display = clamped(CGPoint(x: point.x + flutter.x, y: point.y + flutter.y))

        view.point = display
        view.heading = heading
        view.needsDisplay = true
    }

    /// If Kiko's paws/head are on the butterfly, it flutters away to the far side.
    func catchIfTouching(_ kiko: CGPoint) -> Bool {
        guard running else { return false }
        let t = now
        guard t >= catchReadyAt else { return false }
        let local = CGPoint(x: kiko.x - area.minX, y: kiko.y - area.minY)
        guard abs(local.x - display.x) < unit * 0.34, abs(local.y - display.y) < unit * 0.6 else { return false }

        escapeAway(fromX: kiko.x)
        catchReadyAt = t + 2.2
        return true
    }

    /// She pounced and missed: dart away (and up) so she has to chase again.
    func pounceMiss(kikoX: CGFloat) {
        guard running else { return }
        escapeAway(fromX: kikoX)
        catchReadyAt = now + 1.6
    }

    private func escapeAway(fromX: CGFloat) {
        let local = CGPoint(x: fromX - area.minX, y: 0)
        let dir: CGFloat = point.x >= local.x ? 1 : -1
        target = clamped(CGPoint(x: point.x + dir * unit * CGFloat.random(in: 3.5...5.5),
                                 y: point.y + unit * CGFloat.random(in: 1.2...2.2)))
        escapeUntil = now + 1.1
        vel = CGVector(dx: dir * 420, dy: 260)
    }

    func stop() {
        guard running else { return }
        running = false
        window.orderOut(nil)
    }

    private func clamped(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, unit * 0.3), max(unit * 0.31, area.width - unit * 0.3)),
                y: min(max(p.y, unit * 0.35), max(unit * 0.36, area.height - unit * 0.15)))
    }

    private func wanderTarget(kiko: CGPoint) -> CGPoint {
        let k = CGPoint(x: kiko.x - area.minX, y: kiko.y - area.minY)
        var x = k.x + CGFloat.random(in: -unit * 4.5...unit * 4.5)
        if x < unit * 0.5 || x > area.width - unit * 0.5 {
            x = CGFloat.random(in: unit * 0.5...max(unit * 0.6, area.width - unit * 0.5))
        }
        let y = k.y + CGFloat.random(in: unit * 0.7...unit * 2.1)
        return clamped(CGPoint(x: x, y: y))
    }
}

/// Draws the butterfly: two flapping wing pairs, a slim body, antennae and spots.
final class ButterflyView: NSView {
    var unit: CGFloat = 130
    var point = CGPoint.zero
    /// Direction of travel in radians (screen coords, y up).
    var heading: CGFloat = 0
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill(using: .copy)

        let t = CACurrentMediaTime()
        let flap = 0.55 + 0.45 * abs(CGFloat(sin(t * 18)))

        NSGraphicsContext.saveGraphicsState()
        let move = NSAffineTransform()
        move.translateX(by: point.x, yBy: point.y)
        // Local +Y is "forward" (head); rotate it onto the heading.
        move.rotate(byDegrees: CGFloat(heading * 180 / .pi) - 90)
        move.concat()
        // Drawn small relative to Kiko: a delicate butterfly, not a bird.
        let shrink = NSAffineTransform()
        shrink.scaleX(by: 0.6, yBy: 0.6)
        shrink.concat()

        let foreColor = NSColor(calibratedRed: 0.30, green: 0.62, blue: 1.0, alpha: 0.96)
        let hindColor = NSColor(calibratedRed: 0.56, green: 0.46, blue: 1.0, alpha: 0.95)
        let edgeColor = NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.38, alpha: 0.9)

        for side: CGFloat in [-1, 1] {
            NSGraphicsContext.saveGraphicsState()
            // Wings fold toward the body mid-flap.
            let fold = NSAffineTransform()
            fold.scaleX(by: flap, yBy: 1)
            fold.concat()

            // One shaped wing per side: rounded forewing sweeping into a
            // smaller hindwing, attached at the body.
            let wing = NSBezierPath()
            wing.move(to: NSPoint(x: 0, y: unit * 0.10))
            wing.curve(to: NSPoint(x: side * unit * 0.24, y: unit * 0.15),
                       controlPoint1: NSPoint(x: side * unit * 0.13, y: unit * 0.20),
                       controlPoint2: NSPoint(x: side * unit * 0.22, y: unit * 0.19))
            wing.curve(to: NSPoint(x: side * unit * 0.17, y: -unit * 0.03),
                       controlPoint1: NSPoint(x: side * unit * 0.27, y: unit * 0.08),
                       controlPoint2: NSPoint(x: side * unit * 0.24, y: unit * 0.02))
            wing.curve(to: NSPoint(x: side * unit * 0.10, y: -unit * 0.17),
                       controlPoint1: NSPoint(x: side * unit * 0.15, y: -unit * 0.10),
                       controlPoint2: NSPoint(x: side * unit * 0.13, y: unit * -0.15))
            wing.curve(to: NSPoint(x: 0, y: -unit * 0.07),
                       controlPoint1: NSPoint(x: side * unit * 0.05, y: -unit * 0.14),
                       controlPoint2: NSPoint(x: side * unit * 0.02, y: -unit * 0.11))
            wing.close()
            foreColor.setFill()
            wing.fill()
            edgeColor.setStroke()
            wing.lineWidth = max(1, unit * 0.012)
            wing.stroke()

            // Violet hindwing patch along the lower edge.
            let hind = NSBezierPath()
            hind.move(to: NSPoint(x: side * unit * 0.03, y: -unit * 0.03))
            hind.curve(to: NSPoint(x: side * unit * 0.16, y: -unit * 0.05),
                       controlPoint1: NSPoint(x: side * unit * 0.10, y: -unit * 0.08),
                       controlPoint2: NSPoint(x: side * unit * 0.14, y: -unit * 0.09))
            hind.curve(to: NSPoint(x: side * unit * 0.10, y: -unit * 0.16),
                       controlPoint1: NSPoint(x: side * unit * 0.15, y: -unit * 0.12),
                       controlPoint2: NSPoint(x: side * unit * 0.12, y: -unit * 0.14))
            hind.curve(to: NSPoint(x: side * unit * 0.03, y: -unit * 0.07),
                       controlPoint1: NSPoint(x: side * unit * 0.06, y: -unit * 0.13),
                       controlPoint2: NSPoint(x: side * unit * 0.04, y: -unit * 0.10))
            hind.close()
            hindColor.setFill()
            hind.fill()

            // White spots on the forewing.
            NSColor(calibratedWhite: 1, alpha: 0.9).setFill()
            for (fx, fy, fr) in [(0.16, 0.09, 0.020), (0.20, 0.02, 0.014)] as [(CGFloat, CGFloat, CGFloat)] {
                let r = unit * fr
                NSBezierPath(ovalIn: NSRect(x: side * unit * fx - r, y: unit * fy - r,
                                            width: r * 2, height: r * 2)).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
        }

        // Body and head.
        NSColor(calibratedRed: 0.23, green: 0.16, blue: 0.12, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: -unit * 0.021, y: -unit * 0.12,
                                    width: unit * 0.042, height: unit * 0.24)).fill()
        NSBezierPath(ovalIn: NSRect(x: -unit * 0.038, y: unit * 0.095,
                                    width: unit * 0.076, height: unit * 0.076)).fill()

        // Antennae with clubbed tips.
        edgeColor.setStroke()
        for side: CGFloat in [-1, 1] {
            let a = NSBezierPath()
            a.move(to: NSPoint(x: side * unit * 0.02, y: unit * 0.16))
            a.curve(to: NSPoint(x: side * unit * 0.085, y: unit * 0.27),
                    controlPoint1: NSPoint(x: side * unit * 0.045, y: unit * 0.23),
                    controlPoint2: NSPoint(x: side * unit * 0.07, y: unit * 0.26))
            a.lineWidth = max(1, unit * 0.012)
            a.lineCapStyle = .round
            a.stroke()
            NSColor(calibratedRed: 0.23, green: 0.16, blue: 0.12, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: side * unit * 0.085 - unit * 0.018,
                                        y: unit * 0.27 - unit * 0.018,
                                        width: unit * 0.036, height: unit * 0.036)).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}
