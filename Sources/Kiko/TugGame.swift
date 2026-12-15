import AppKit

/// Tug of war: a bamboo stick runs from Kiko's mouth to a handle you grab and pull.
/// Kiko (in Pet) pulls the other way; this class draws the stick and handles the dragging.
final class TugGame {
    private let window: NSPanel
    private let view = TugView(frame: .zero)
    private var area = CGRect.zero
    private(set) var running = false
    /// The handle you pull, in screen coordinates.
    var handle = CGPoint.zero
    var dragging: Bool { view.dragging }
    /// How fast you're yanking the handle to the left, in points per second. Fades quickly.
    private(set) var jerk: CGFloat = 0
    private var lastDrag = CGPoint.zero, lastDragT: TimeInterval = 0

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.contentView = view
        view.onDrag = { [weak self] in self?.dragged() }
    }

    private func dragged() {
        let p = NSEvent.mouseLocation
        let now = ProcessInfo.processInfo.systemUptime
        if lastDragT > 0, now - lastDragT > 0.001, now - lastDragT < 0.2 {
            let vx = (p.x - lastDrag.x) / CGFloat(now - lastDragT)
            jerk = max(jerk, -vx)                 // only pulling left counts
        }
        lastDrag = p
        lastDragT = now
        handle = p
    }

    /// Lets the yank fade out; call every frame.
    func decay(_ dt: Double) { jerk *= CGFloat(pow(0.004, dt)) }

    func start(area: CGRect, unit: CGFloat, handle h: CGPoint) {
        self.area = area
        window.setFrame(area, display: true)
        view.frame = NSRect(origin: .zero, size: area.size)
        view.unit = unit
        view.hint = true
        handle = h
        jerk = 0
        lastDragT = 0
        running = true
        window.orderFrontRegardless()
    }

    /// Redraws the stick from Kiko's mouth to the handle (both screen coordinates).
    func update(mouth: CGPoint, showHint: Bool) {
        guard running else { return }
        view.mouth = CGPoint(x: mouth.x - area.minX, y: mouth.y - area.minY)
        view.handle = CGPoint(x: handle.x - area.minX, y: handle.y - area.minY)
        view.hint = showHint
        view.needsDisplay = true
        // only the handle catches the mouse
        let m = NSEvent.mouseLocation
        let over = view.dragging || hypot(m.x - handle.x, m.y - handle.y) < view.unit * 0.32
        if window.ignoresMouseEvents == over { window.ignoresMouseEvents = !over }
    }

    func stop() {
        running = false
        view.dragging = false
        window.ignoresMouseEvents = true
        window.orderOut(nil)
    }
}

final class TugView: NSView {
    var unit: CGFloat = 130
    var mouth = CGPoint.zero
    var handle = CGPoint.zero
    var hint = true
    var dragging = false
    var onDrag: (() -> Void)?
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { dragging = true; onDrag?() }
    override func mouseDragged(with event: NSEvent) { onDrag?() }
    override func mouseUp(with event: NSEvent) { dragging = false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill(using: .copy)
        let w = unit * 0.07
        // the stick
        let stick = NSBezierPath()
        stick.move(to: handle)
        stick.line(to: mouth)
        stick.lineWidth = w
        stick.lineCapStyle = .round
        NSColor(red: 0.47, green: 0.66, blue: 0.27, alpha: 1).setStroke()
        stick.stroke()
        let shine = NSBezierPath()
        shine.move(to: NSPoint(x: handle.x, y: handle.y + w * 0.2))
        shine.line(to: NSPoint(x: mouth.x, y: mouth.y + w * 0.2))
        shine.lineWidth = w * 0.3
        NSColor(red: 0.72, green: 0.85, blue: 0.48, alpha: 0.8).setStroke()
        shine.stroke()
        // bamboo nodes along it
        let len = hypot(mouth.x - handle.x, mouth.y - handle.y)
        if len > 1 {
            let n = Int(len / (unit * 0.32))
            NSColor(red: 0.33, green: 0.5, blue: 0.2, alpha: 1).setFill()
            for i in 1..<max(1, n) {
                let t = CGFloat(i) / CGFloat(n)
                let p = CGPoint(x: handle.x + (mouth.x - handle.x) * t, y: handle.y + (mouth.y - handle.y) * t)
                NSBezierPath(ovalIn: NSRect(x: p.x - w * 0.6, y: p.y - w * 0.6, width: w * 1.2, height: w * 1.2)).fill()
            }
        }
        // the handle
        let r = unit * 0.13
        NSColor(red: 0.98, green: 0.92, blue: 0.78, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: handle.x - r, y: handle.y - r, width: r * 2, height: r * 2)).fill()
        NSColor(red: 0.47, green: 0.66, blue: 0.27, alpha: 1).setStroke()
        let ring = NSBezierPath(ovalIn: NSRect(x: handle.x - r, y: handle.y - r, width: r * 2, height: r * 2))
        ring.lineWidth = 3
        ring.stroke()
        if hint {
            let s = "grab & pull ←" as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .bold),
                                                        .foregroundColor: NSColor(red: 0.27, green: 0.16, blue: 0.11, alpha: 1)]
            let sz = s.size(withAttributes: attrs)
            let box = NSRect(x: handle.x - sz.width / 2 - 8, y: handle.y + r + 8, width: sz.width + 16, height: sz.height + 8)
            NSColor(red: 1, green: 0.985, blue: 0.96, alpha: 0.95).setFill()
            NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9).fill()
            s.draw(at: NSPoint(x: box.minX + 8, y: box.minY + 4), withAttributes: attrs)
        }
    }
}
