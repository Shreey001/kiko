import AppKit

/// "Catch the falling leaves": bamboo leaves drift down the screen for 30 seconds.
/// Touch one with the pointer to catch it (no clicking, so you never click a desktop
/// icon by accident); any that reach the bottom near Kiko, she eats.
final class LeafGame {
    struct Leaf { var p: CGPoint; var vy: CGFloat; var sway: CGFloat; var phase: CGFloat; var rot: CGFloat; var caught = false; var fade: CGFloat = 1 }

    private let window: NSPanel
    private let view = LeafView(frame: .zero)
    private(set) var running = false
    private(set) var you = 0, kiko = 0
    private var timeLeft: Double = 0
    private var spawnIn: Double = 0
    private var area = CGRect.zero
    private var unit: CGFloat = 130
    var onFinish: ((Int, Int) -> Void)?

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
        view.onClickLeaf = { [weak self] i in self?.catchLeaf(i) }
    }

    func start(area: CGRect, unit: CGFloat) {
        self.area = area
        self.unit = unit
        window.setFrame(area, display: true)
        view.frame = NSRect(origin: .zero, size: area.size)
        view.unit = unit
        view.leaves = []
        you = 0; kiko = 0
        timeLeft = 30
        spawnIn = 0.3
        running = true
        window.orderFrontRegardless()
    }

    /// The x (screen) of the leaf Kiko should run for: the lowest one still falling.
    var target: CGFloat? {
        view.leaves.filter { !$0.caught }.min(by: { $0.p.y < $1.p.y }).map { area.minX + $0.p.x }
    }

    var scoreText: String { "you \(you) · kiko \(kiko)" }

    /// Advances the game. `kikoX` is Kiko's screen x. Returns true when Kiko just ate a leaf.
    @discardableResult
    func step(_ dt: Double, kikoX: CGFloat) -> Bool {
        guard running else { return false }
        timeLeft -= dt
        spawnIn -= dt
        if spawnIn <= 0, timeLeft > 1.5 {
            spawnIn = Double.random(in: 0.55...1.0)
            let x = CGFloat.random(in: unit * 0.6...(area.width - unit * 1.6))
            view.leaves.append(Leaf(p: CGPoint(x: x, y: area.height + 20), vy: .random(in: 90...150),
                                    sway: .random(in: 18...40), phase: .random(in: 0...6), rot: .random(in: 0...360)))
        }
        var ate = false
        let kx = kikoX - area.minX
        for i in view.leaves.indices {
            if view.leaves[i].caught { view.leaves[i].fade -= CGFloat(dt) * 3; continue }
            view.leaves[i].phase += CGFloat(dt) * 2.4
            view.leaves[i].p.y -= view.leaves[i].vy * CGFloat(dt)
            view.leaves[i].p.x += cos(view.leaves[i].phase) * view.leaves[i].sway * CGFloat(dt)
            view.leaves[i].rot += CGFloat(dt) * 60
            if view.leaves[i].p.y < unit * 0.55 {
                view.leaves[i].caught = true
                if abs(view.leaves[i].p.x - kx) < unit * 0.6 { kiko += 1; ate = true }
            }
        }
        view.leaves.removeAll { $0.caught && $0.fade <= 0 }
        view.needsDisplay = true

        // Hovering catches: the game window never takes clicks, they go straight through.
        let m = NSEvent.mouseLocation
        let local = CGPoint(x: m.x - area.minX, y: m.y - area.minY)
        if let i = view.leafIndex(at: local, generous: true) { catchLeaf(i) }

        if timeLeft <= 0 && view.leaves.allSatisfy({ $0.caught }) { stop() }
        return ate
    }

    private func catchLeaf(_ i: Int) {
        guard running, view.leaves.indices.contains(i), !view.leaves[i].caught else { return }
        view.leaves[i].caught = true
        you += 1
    }

    func stop() {
        guard running else { return }
        running = false
        window.ignoresMouseEvents = true
        window.orderOut(nil)
        onFinish?(you, kiko)
    }
}

final class LeafView: NSView {
    var leaves: [LeafGame.Leaf] = []
    var unit: CGFloat = 130
    var onClickLeaf: ((Int) -> Void)?
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var leafSize: CGFloat { unit * 0.32 }

    /// `generous` widens the catch radius for hovering, so a leaf is easy to touch.
    func leafIndex(at p: CGPoint, generous: Bool = false) -> Int? {
        let r = leafSize * (generous ? 0.8 : 0.6)
        return leaves.indices.last { !leaves[$0].caught && hypot(leaves[$0].p.x - p.x, leaves[$0].p.y - p.y) < r }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let i = leafIndex(at: p) { onClickLeaf?(i) }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill(using: .copy)
        let img = Sprites.get("prop_leaves")
        let w = leafSize, h = w * img.units.height / img.units.width
        for l in leaves {
            NSGraphicsContext.saveGraphicsState()
            let t = NSAffineTransform()
            t.translateX(by: l.p.x, yBy: l.p.y)
            t.rotate(byDegrees: l.rot)
            t.scaleX(by: l.caught ? 1 + (1 - l.fade) * 0.6 : 1, yBy: l.caught ? 1 + (1 - l.fade) * 0.6 : 1)
            t.concat()
            img.image.draw(in: NSRect(x: -w / 2, y: -h / 2, width: w, height: h), from: .zero, operation: .sourceOver, fraction: max(0, l.fade))
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
