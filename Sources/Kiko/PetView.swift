import AppKit
import QuartzCore

/// A little thing floating around Kiko: hearts, sparkles, raindrops, snow, leaves, petals, fireflies, confetti.
struct Particle {
    enum Kind { case heart, sparkle, rain, snow, leaf, petal, firefly, confetti, zap, note }
    var kind: Kind
    var p: CGPoint          // view coordinates
    var v: CGVector         // points per second
    var life: Double        // seconds left
    var maxLife: Double
    var size: CGFloat
    var rot: CGFloat = 0
    var spin: CGFloat = 0
    var hue: CGFloat = 0
}

/// Draws Kiko, the speech bubble and particles, and reports clicks, drags and right-clicks.
/// Kiko stands on `baseline`, centred horizontally, with her real size taken from the sprite manifest.
final class PetView: NSView {
    var sprite: Sprite? {
        didSet {
            // Cross-fade pose changes over a few frames instead of popping
            // straight from one drawing to the next.
            if let old = oldValue, old !== sprite, sprite != nil {
                previousSprite = old
                let now = CACurrentMediaTime()
                // Adapt the fade to how long the last pose was held: frequent
                // cycle frames get a short blend (no perpetual ghosting),
                // while a pose held for a second or more melts in slowly.
                if lastSpriteChangedAt >= 0 {
                    let heldFor = now - lastSpriteChangedAt
                    spriteBlendDuration = min(0.16, max(0.045, heldFor * 0.45))
                }
                lastSpriteChangedAt = now
                spriteChangedAt = now
            } else if sprite == nil {
                previousSprite = nil
            }
            if sprite !== oldValue { needsDisplay = true }
        }
    }
    var facingLeft = false {
        didSet {
            if facingLeft != oldValue {
                // Turn through a brief edge-on squash rather than mirror-pop.
                facingFrom = facingScale(at: CACurrentMediaTime())
                facingTarget = facingLeft ? -1 : 1
                facingChangedAt = CACurrentMediaTime()
                needsDisplay = true
            }
        }
    }
    var lift: CGFloat = 0 { didSet { if lift != oldValue { needsDisplay = true } } }
    var shake: CGFloat = 0 { didSet { if shake != oldValue { needsDisplay = true } } }
    var bubble: String? { didSet { if bubble != oldValue { needsDisplay = true } } }
    var unit: CGFloat = 130 { didSet { needsDisplay = true } }   // Kiko's sitting height in points
    var look: Look = .normal { didSet { if look != oldValue { needsDisplay = true } } }
    var glow: CGFloat = 0 { didSet { if glow != oldValue { needsDisplay = true } } }
    /// A prop drawn in Kiko's paws (the apple), sized in Kiko units, centred on the sprite's hold point.
    var held: (sprite: Sprite, width: CGFloat, hold: CGPoint)? { didSet { needsDisplay = true } }
    /// When set, Kiko is only drawn inside this rectangle: she's behind a window edge.
    var clipRect: NSRect? { didSet { if clipRect != oldValue { needsDisplay = true } } }
    /// 0...1: a soft contact shadow under her feet, grounding grounded poses.
    var contactShadow: CGFloat = 0 { didSet { if contactShadow != oldValue { needsDisplay = true } } }
    var particles: [Particle] = [] { didSet { if !particles.isEmpty || !oldValue.isEmpty { needsDisplay = true } } }

    // Pose cross-fade and turn state. The fade is only a few frames long;
    // drawing the old pose underneath while the new one fades in softens the
    // pop between sprite frames without any ghosting at rest.
    private var previousSprite: Sprite?
    private var spriteChangedAt: CFTimeInterval = -1
    private var lastSpriteChangedAt: CFTimeInterval = -1
    private var spriteBlendDuration: CFTimeInterval = 0.09
    private var facingFrom: CGFloat = 1
    private var facingTarget: CGFloat = 1
    private var facingChangedAt: CFTimeInterval = -1

    private func smoothStep(_ t: CGFloat) -> CGFloat {
        let x = min(1, max(0, t))
        return x * x * (3 - 2 * x)
    }

    private func facingScale(at now: CFTimeInterval) -> CGFloat {
        guard facingChangedAt >= 0 else { return facingTarget }
        let t = smoothStep(CGFloat((now - facingChangedAt) / 0.22))
        return facingFrom + (facingTarget - facingFrom) * t
    }

    /// Height of Kiko's feet inside the view. Leaves room below for legs and tails that hang over an edge.
    var baseline: CGFloat = 6
    static let bubbleSpace: CGFloat = 80

    var onClick: ((Int) -> Void)?
    var onRightClick: ((NSEvent) -> Void)?
    var onDragStart: (() -> Void)?
    var onDrag: ((CGPoint) -> Void)?
    var onDragEnd: ((CGVector) -> Void)?       // release velocity, points per second

    private var dragging = false
    private var downPoint = CGPoint.zero
    private var lastPoint = CGPoint.zero
    private var samples: [(t: TimeInterval, p: CGPoint)] = []
    /// Spin of the sprite in degrees (when she's a rolling ball).
    var rotation: CGFloat = 0 { didSet { if rotation != oldValue { needsDisplay = true } } }
    /// Volume-preserving squash & stretch around the bottom-center foot pivot.
    var scaleX: CGFloat = 1 { didSet { if scaleX != oldValue { needsDisplay = true } } }
    var scaleY: CGFloat = 1 { didSet { if scaleY != oldValue { needsDisplay = true } } }
    /// Forward lean in degrees (positive = leans in the direction she is facing).
    var tilt: CGFloat = 0 { didSet { if tilt != oldValue { needsDisplay = true } } }

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: layout

    private func rect(for s: Sprite) -> NSRect {
        let w = s.units.width * unit, h = s.units.height * unit
        return NSRect(x: bounds.midX - w / 2 + shake, y: baseline + lift - s.base * h, width: w, height: h)
    }

    var spriteRect: NSRect {
        guard let s = sprite else { return .zero }
        return rect(for: s)
    }

    private var bubbleAttrs: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
         .foregroundColor: NSColor(red: 0.27, green: 0.16, blue: 0.11, alpha: 1)]
    }

    private func bubbleRect(for text: String) -> NSRect {
        let maxW = min(bounds.width - 12, 230)
        let r = (text as NSString).boundingRect(with: NSSize(width: maxW - 24, height: 300),
                                                options: [.usesLineFragmentOrigin], attributes: bubbleAttrs)
        let w = ceil(r.width) + 24, h = ceil(r.height) + 14
        var top = spriteRect.maxY
        if let c = clipRect { top = min(top, c.maxY) }
        let y = min(top + 6, bounds.height - h - 4)
        return NSRect(x: (bounds.width - w) / 2, y: y, width: w, height: h)
    }

    // MARK: drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill(using: .copy)

        if let s = sprite {
            let r = spriteRect
            let now = CACurrentMediaTime()
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.imageInterpolation = .high
            if let c = clipRect { NSBezierPath(rect: c).addClip() }
            if contactShadow > 0.01 {
                // A soft pool of shadow stays on the surface while she bobs
                // above it; it shrinks and fades as she rises.
                let hgt = max(5, unit * 0.055)
                let wdt = r.width * 0.62 * (1 - max(-2, min(8, lift)) * 0.012)
                let cy = baseline
                let fade = min(1, max(0.35, 1 - lift * 0.03)) * contactShadow
                for (scale, alpha) in [(1.0, 0.045), (0.78, 0.06), (0.55, 0.075)] as [(CGFloat, CGFloat)] {
                    let sr = NSRect(x: r.midX - wdt * scale / 2, y: cy - hgt * scale / 2,
                                    width: wdt * scale, height: hgt * scale)
                    NSColor.black.withAlphaComponent(alpha * fade).setFill()
                    NSBezierPath(ovalIn: sr).fill()
                }
            }
            if rotation != 0 {
                let t = NSAffineTransform()
                t.translateX(by: r.midX, yBy: r.midY)
                t.rotate(byDegrees: rotation)
                t.translateX(by: -r.midX, yBy: -r.midY)
                t.concat()
            }
            let fx = facingScale(at: now)
            if fx != 1 {
                let t = NSAffineTransform()
                t.translateX(by: r.midX, yBy: 0)
                t.scaleX(by: fx, yBy: 1)
                t.translateX(by: -r.midX, yBy: 0)
                t.concat()
            }
            if scaleX != 1 || scaleY != 1 || tilt != 0 {
                let pivotY = baseline + lift
                let t = NSAffineTransform()
                t.translateX(by: r.midX, yBy: pivotY)
                if tilt != 0 { t.rotate(byDegrees: -tilt) }
                if scaleX != 1 || scaleY != 1 { t.scaleX(by: scaleX, yBy: scaleY) }
                t.translateX(by: -r.midX, yBy: -pivotY)
                t.concat()
            }
            if glow > 0.01 {   // a warm halo while charging
                let sh = NSShadow()
                sh.shadowColor = NSColor(red: 1, green: 0.82, blue: 0.35, alpha: 0.85 * glow)
                sh.shadowBlurRadius = 10 + 8 * glow
                sh.shadowOffset = .zero
                sh.set()
            }
            var blend: CGFloat = 1
            if let prev = previousSprite {
                blend = smoothStep(CGFloat((now - spriteChangedAt) / spriteBlendDuration))
                if blend >= 1 {
                    previousSprite = nil
                } else {
                    // The outgoing pose stays underneath; the incoming pose
                    // fades in over it, so limb positions blend instead of pop.
                    prev.image(for: look).draw(in: rect(for: prev), from: .zero, operation: .sourceOver, fraction: 1)
                }
            }
            s.image(for: look).draw(in: r, from: .zero, operation: .sourceOver, fraction: blend)
            if blend < 1 || abs(fx - facingTarget) > 0.001 { needsDisplay = true }
            if let h = held {
                let w = h.width * unit, ht = w * h.sprite.units.height / h.sprite.units.width
                let c = CGPoint(x: r.minX + h.hold.x * r.width, y: r.minY + h.hold.y * r.height)
                h.sprite.image(for: look).draw(in: NSRect(x: c.x - w / 2, y: c.y - ht / 2, width: w, height: ht), from: .zero, operation: .sourceOver, fraction: 1)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        for p in particles { draw(p) }
        if let text = bubble { drawBubble(text) }
    }

    private func draw(_ p: Particle) {
        let a = CGFloat(max(0, min(1, p.life / max(0.01, p.maxLife) * 2.2)))   // fade out at the end
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: p.p.x, yBy: p.p.y)
        t.rotate(byDegrees: p.rot)
        t.concat()
        let s = p.size
        switch p.kind {
        case .heart:
            NSColor(red: 0.95, green: 0.38, blue: 0.48, alpha: a).setFill()
            let h = NSBezierPath()
            h.move(to: NSPoint(x: 0, y: -s * 0.55))
            h.curve(to: NSPoint(x: 0, y: s * 0.3), controlPoint1: NSPoint(x: -s * 1.1, y: -s * 0.05), controlPoint2: NSPoint(x: -s * 0.55, y: s * 0.75))
            h.curve(to: NSPoint(x: 0, y: -s * 0.55), controlPoint1: NSPoint(x: s * 0.55, y: s * 0.75), controlPoint2: NSPoint(x: s * 1.1, y: -s * 0.05))
            h.fill()
        case .sparkle, .zap:
            (p.kind == .zap ? NSColor(red: 1, green: 0.85, blue: 0.2, alpha: a) : NSColor(red: 1, green: 0.93, blue: 0.6, alpha: a)).setFill()
            let st = NSBezierPath()
            st.move(to: NSPoint(x: 0, y: s))
            st.curve(to: NSPoint(x: s, y: 0), controlPoint1: NSPoint(x: s * 0.12, y: s * 0.12), controlPoint2: NSPoint(x: s * 0.12, y: s * 0.12))
            st.curve(to: NSPoint(x: 0, y: -s), controlPoint1: NSPoint(x: s * 0.12, y: -s * 0.12), controlPoint2: NSPoint(x: s * 0.12, y: -s * 0.12))
            st.curve(to: NSPoint(x: -s, y: 0), controlPoint1: NSPoint(x: -s * 0.12, y: -s * 0.12), controlPoint2: NSPoint(x: -s * 0.12, y: -s * 0.12))
            st.curve(to: NSPoint(x: 0, y: s), controlPoint1: NSPoint(x: -s * 0.12, y: s * 0.12), controlPoint2: NSPoint(x: -s * 0.12, y: s * 0.12))
            st.fill()
        case .rain:
            NSColor(red: 0.6, green: 0.75, blue: 0.95, alpha: 0.7 * a).setStroke()
            let l = NSBezierPath()
            l.move(to: NSPoint(x: 0, y: 0)); l.line(to: NSPoint(x: -s * 0.2, y: s))
            l.lineWidth = 1.4; l.lineCapStyle = .round; l.stroke()
        case .snow:
            NSColor(white: 1, alpha: 0.92 * a).setFill()
            NSBezierPath(ovalIn: NSRect(x: -s / 2, y: -s / 2, width: s, height: s)).fill()
        case .leaf, .petal, .confetti:
            let c: NSColor
            switch p.kind {
            case .leaf: c = NSColor(hue: 0.06 + p.hue * 0.06, saturation: 0.8, brightness: 0.85, alpha: a)
            case .petal: c = NSColor(red: 1, green: 0.75, blue: 0.82, alpha: a)
            default: c = NSColor(hue: p.hue, saturation: 0.75, brightness: 0.95, alpha: a)
            }
            c.setFill()
            if p.kind == .confetti { NSBezierPath(rect: NSRect(x: -s / 2, y: -s / 4, width: s, height: s / 2)).fill() }
            else { NSBezierPath(ovalIn: NSRect(x: -s / 2, y: -s / 4, width: s, height: s / 2)).fill() }
        case .firefly:
            let pulse = 0.5 + 0.5 * sin(p.life * 6)
            NSColor(red: 1, green: 0.95, blue: 0.5, alpha: 0.25 * a * pulse).setFill()
            NSBezierPath(ovalIn: NSRect(x: -s * 1.5, y: -s * 1.5, width: s * 3, height: s * 3)).fill()
            NSColor(red: 1, green: 0.97, blue: 0.7, alpha: a * pulse).setFill()
            NSBezierPath(ovalIn: NSRect(x: -s / 2, y: -s / 2, width: s, height: s)).fill()
        case .note:
            // A little music note: round head, stem and a flag.
            let c = NSColor(hue: p.hue, saturation: 0.62, brightness: 0.82, alpha: a)
            c.setFill()
            NSBezierPath(ovalIn: NSRect(x: -s * 0.52, y: -s * 0.42, width: s * 1.0, height: s * 0.72)).fill()
            c.setStroke()
            let stem = NSBezierPath()
            stem.move(to: NSPoint(x: s * 0.42, y: s * 0.05))
            stem.line(to: NSPoint(x: s * 0.42, y: s * 1.15))
            stem.lineWidth = max(1, s * 0.17)
            stem.lineCapStyle = .round
            stem.stroke()
            let flag = NSBezierPath()
            flag.move(to: NSPoint(x: s * 0.42, y: s * 1.15))
            flag.curve(to: NSPoint(x: s * 1.02, y: s * 0.52),
                       controlPoint1: NSPoint(x: s * 0.95, y: s * 1.12),
                       controlPoint2: NSPoint(x: s * 1.02, y: s * 0.82))
            flag.lineWidth = max(1, s * 0.19)
            flag.lineCapStyle = .round
            flag.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawBubble(_ text: String) {
        let r = bubbleRect(for: text)
        let path = NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12)
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: r.midX - 7, y: r.minY + 1))
        tail.line(to: NSPoint(x: r.midX, y: r.minY - 7))
        tail.line(to: NSPoint(x: r.midX + 7, y: r.minY + 1))
        tail.close()

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(red: 0.35, green: 0.18, blue: 0.08, alpha: 0.25)
        shadow.shadowBlurRadius = 8
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        NSColor(red: 1, green: 0.985, blue: 0.96, alpha: 0.98).setFill()
        path.fill()
        tail.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor(red: 0.95, green: 0.85, blue: 0.76, alpha: 1).setStroke()
        path.lineWidth = 1
        path.stroke()
        (text as NSString).draw(with: r.insetBy(dx: 12, dy: 7), options: [.usesLineFragmentOrigin], attributes: bubbleAttrs)
    }

    // MARK: hit testing (transparent pixels click through)

    func hits(_ p: NSPoint) -> Bool {
        if let text = bubble, bubbleRect(for: text).contains(p) { return true }
        if let c = clipRect, !c.contains(p) { return false }
        let r = spriteRect
        guard let s = sprite, r.contains(p) else { return false }
        var u = (p.x - r.minX) / r.width
        if facingLeft { u = 1 - u }
        let v = 1 - (p.y - r.minY) / r.height
        return s.alpha(u: u, v: v) > 0.15
    }

    // MARK: mouse

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { onRightClick?(event); return }   // ctrl-click = right-click
        dragging = false
        downPoint = NSEvent.mouseLocation
        lastPoint = downPoint
        samples = [(event.timestamp, downPoint)]
    }

    override func rightMouseDown(with event: NSEvent) { onRightClick?(event) }

    override func mouseDragged(with event: NSEvent) {
        let p = NSEvent.mouseLocation
        if !dragging, hypot(p.x - downPoint.x, p.y - downPoint.y) > 4 {
            dragging = true
            onDragStart?()
        }
        if dragging {
            onDrag?(CGPoint(x: p.x - lastPoint.x, y: p.y - lastPoint.y))
            lastPoint = p
        }
        samples.append((event.timestamp, p))
        samples.removeAll { event.timestamp - $0.t > 0.09 }
    }

    override func mouseUp(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { return }
        if dragging {
            // how fast she was moving when you let go (over the last ~0.09 s)
            var v = CGVector(dx: 0, dy: 0)
            if let first = samples.first, let lastS = samples.last, lastS.t - first.t > 0.008 {
                let dt = CGFloat(lastS.t - first.t)
                v = CGVector(dx: (lastS.p.x - first.p.x) / dt, dy: (lastS.p.y - first.p.y) / dt)
            }
            if event.timestamp - (samples.last?.t ?? 0) > 0.06 { v = CGVector(dx: 0, dy: 0) }   // held still before letting go
            onDragEnd?(v)
        } else { onClick?(event.clickCount) }
        dragging = false
    }

    var isDragging: Bool { dragging }
}
