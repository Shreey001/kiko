import AppKit

/// A snack on the floor: dropped near Kiko, it falls with a little bounce and waits to be picked up.
final class Food {
    enum Kind { case apple, bamboo }

    private let window: NSPanel
    private let imageView = NSImageView(frame: .zero)
    private(set) var position = CGPoint.zero   // bottom-centre, screen coordinates
    private var timer: Timer?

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
        imageView.imageScaling = .scaleProportionallyUpOrDown
        window.contentView = imageView
    }

    func drop(_ kind: Kind, at p: CGPoint, unit: CGFloat) {
        let s = Sprites.get(kind == .apple ? "prop_apple" : "prop_leaves")
        let w = unit * (kind == .apple ? 0.18 : 0.42)
        let h = w * s.units.height / s.units.width
        position = p
        imageView.image = s.image
        let startY = p.y + unit * 1.4
        window.setFrame(NSRect(x: p.x - w / 2, y: startY, width: w, height: h), display: true)
        window.alphaValue = 1
        window.orderFrontRegardless()

        // fall, then two little bounces
        timer?.invalidate()
        fallY = startY
        fallV = 0
        bounces = 0
        size = CGSize(width: w, height: h)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.step() }
    }

    private var fallY: CGFloat = 0, fallV: CGFloat = 0, bounces = 0
    private var size = CGSize.zero

    private func step() {
        fallV -= 2200 / 60
        fallY += fallV / 60
        if fallY <= position.y {
            fallY = position.y
            bounces += 1
            fallV = -fallV * 0.35
            if bounces >= 3 { timer?.invalidate() }
        }
        window.setFrameOrigin(CGPoint(x: position.x - size.width / 2, y: fallY))
    }

    func pickUp() {
        timer?.invalidate()
        window.orderOut(nil)
    }
}
