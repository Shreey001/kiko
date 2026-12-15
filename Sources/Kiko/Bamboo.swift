import AppKit

/// Kiko's bamboo: a stalk growing up from the bottom-right of the screen. It grows when Kiko is fed.
/// It never catches the mouse.
final class Bamboo {
    let window: NSPanel
    private let view = BambooView(frame: .zero)

    /// Screen x of the stalk's centre line, and the height of its top above the ground.
    private(set) var stalkX: CGFloat = 0
    private(set) var groundY: CGFloat = 0
    private(set) var height: CGFloat = 0
    /// Screen y of the top of the stalk itself (below the leafy crown).
    var stalkTop: CGFloat { groundY + height - unitCache * 0.35 }
    private var unitCache: CGFloat = 130

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.alphaValue = 0
    }

    private(set) var visible = false

    /// Fades the bamboo in or out. It only shows while Kiko climbs it, or right after it grows.
    func setVisible(_ v: Bool) {
        guard v != visible else { return }
        visible = v
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.45
            window.animator().alphaValue = v ? 1 : 0
        }
    }

    /// Lays the stalk out against the right edge of `area`. `growth` is how much bamboo Kiko has eaten.
    func layout(area: CGRect, unit: CGFloat, growth: Int) {
        let h = min(area.height * 0.72, unit * (2.1 + 0.16 * CGFloat(growth)))
        let w = unit * 0.95
        stalkX = area.maxX - unit * 0.55
        groundY = area.minY
        height = h
        unitCache = unit
        view.unit = unit
        let frame = NSRect(x: stalkX - w / 2, y: area.minY, width: w, height: h + unit * 0.4)
        window.setFrame(frame, display: true)
        view.frame = NSRect(origin: .zero, size: frame.size)
        view.needsDisplay = true
    }

    func show() { window.orderFrontRegardless() }
}

final class BambooView: NSView {
    var unit: CGFloat = 130
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill(using: .copy)
        let stalk = Sprites.get("prop_stalk"), crown = Sprites.get("prop_branch"), leaves = Sprites.get("prop_leaves")

        // the stalk: the segment picture repeated upwards
        let sw = unit * CGFloat(Sprites.number("_stalk_w", default: 0.065))
        let sh = sw * stalk.units.height / stalk.units.width
        var y: CGFloat = 0
        let top = bounds.height - unit * 0.75
        while y < top {
            let h = min(sh, top - y)
            stalk.image.draw(in: NSRect(x: bounds.midX - sw / 2, y: y, width: sw, height: h),
                             from: NSRect(x: 0, y: 0, width: stalk.image.size.width, height: stalk.image.size.height * h / sh),
                             operation: .sourceOver, fraction: 1)
            y += sh - 1
        }

        // a few leaf sprigs up the stalk, alternating sides
        let lw = unit * 0.32, lh = lw * leaves.units.height / leaves.units.width
        var side: CGFloat = 1, ly = unit * 0.7
        while ly < top - unit * 0.6 {
            NSGraphicsContext.saveGraphicsState()
            let t = NSAffineTransform()
            t.translateX(by: bounds.midX, yBy: ly)
            t.rotate(byDegrees: side > 0 ? -35 : 35)
            t.concat()
            leaves.image.draw(in: NSRect(x: side > 0 ? 0 : -lw, y: 0, width: lw, height: lh), from: .zero, operation: .sourceOver, fraction: 0.9)
            NSGraphicsContext.restoreGraphicsState()
            side *= -1
            ly += unit * 0.65
        }

        // leafy crown on top
        let cw = unit * 0.62, ch = cw * crown.units.height / crown.units.width
        crown.image.draw(in: NSRect(x: bounds.midX - cw / 2, y: top - ch * 0.35, width: cw, height: ch), from: .zero, operation: .sourceOver, fraction: 1)
    }
}
