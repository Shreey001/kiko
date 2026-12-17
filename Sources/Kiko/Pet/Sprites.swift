import AppKit
import CoreImage

/// How Kiko looks right now: normal, glowing and bright while charging, faded when the battery is low.
enum Look { case normal, charged, low }

/// One transparent PNG plus its pixels, for click-through hit testing.
final class Sprite {
    let image: NSImage
    private let rep: NSBitmapImageRep

    /// Size in "Kiko units": 1.0 = Kiko's sitting height.
    let units: CGSize
    /// Where the bamboo stalk sits across the frame (climb and slide frames), 0...1 from the left.
    let stalk: CGFloat?
    /// For poses that rest on a line drawn in the picture (lying on a ledge): its height from the bottom, 0...1.
    let base: CGFloat
    /// Where the paws are (for holding a prop), as fractions of the frame from the bottom-left.
    let hold: CGPoint?
    /// Tug-of-war frames: where the stick leaves the picture on the left, 0...1 from the bottom.
    let stickY: CGFloat?

    init?(url: URL, info: [String: Double]?) {
        guard let data = try? Data(contentsOf: url),
              let rep = NSBitmapImageRep(data: data) else { return nil }
        self.rep = rep
        let img = NSImage(size: NSSize(width: rep.pixelsWide, height: rep.pixelsHigh))
        img.addRepresentation(rep)
        image = img
        units = CGSize(width: info?["w"] ?? 1, height: info?["h"] ?? 1)
        stalk = info?["stalk"].map { CGFloat($0) }
        base = CGFloat(info?["base"] ?? 0)
        if let hx = info?["hx"], let hy = info?["hy"] { hold = CGPoint(x: hx, y: hy) } else { hold = nil }
        stickY = info?["stickY"].map { CGFloat($0) }
    }

    private var variants: [Look: NSImage] = [:]
    private static let ci = CIContext()

    /// The picture tinted for a look: brighter and richer when charged, faded and dimmer when low.
    func image(for look: Look) -> NSImage {
        if look == .normal { return image }
        if let v = variants[look] { return v }
        guard let cg = rep.cgImage, let f = CIFilter(name: "CIColorControls") else { return image }
        let input = CIImage(cgImage: cg)
        f.setValue(input, forKey: kCIInputImageKey)
        f.setValue(look == .low ? 0.3 : 1.3, forKey: kCIInputSaturationKey)
        f.setValue(look == .low ? -0.07 : 0.035, forKey: kCIInputBrightnessKey)
        f.setValue(look == .low ? 0.88 : 1.06, forKey: kCIInputContrastKey)
        guard let out = f.outputImage, let res = Sprite.ci.createCGImage(out, from: input.extent) else { return image }
        let v = NSImage(cgImage: res, size: image.size)
        variants[look] = v
        return v
    }

    /// Alpha at a point given as fractions of the image. `v` is measured from the top.
    func alpha(u: CGFloat, v: CGFloat) -> CGFloat {
        let x = Int(u * CGFloat(rep.pixelsWide))
        let y = Int(v * CGFloat(rep.pixelsHigh))
        guard x >= 0, y >= 0, x < rep.pixelsWide, y < rep.pixelsHigh else { return 0 }
        return rep.colorAt(x: x, y: y)?.alphaComponent ?? 0
    }
}

enum Sprites {
    private static var cache: [String: Sprite] = [:]

    /// The Sprites folder: inside Kiko.app it is Contents/Resources/Sprites; with `swift run`
    /// it lives in the package's resource bundle.
    private static let root: URL? = {
        if let u = Bundle.main.resourceURL?.appendingPathComponent("Sprites"),
           FileManager.default.fileExists(atPath: u.path) { return u }
        return Bundle.module.resourceURL?.appendingPathComponent("Sprites")
    }()

    /// Every file under Sprites/ by its file name, so sprites can sit in group folders
    /// (Idle/, Moving/, Moods/…) while code keeps asking for them by name alone.
    private static let index: [String: URL] = {
        guard let root = root,
              let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [:] }
        var out: [String: URL] = [:]
        for case let u as URL in e where !u.hasDirectoryPath { out[u.lastPathComponent] = u }
        return out
    }()

    private static func url(_ name: String, _ ext: String) -> URL? { index["\(name).\(ext)"] }

    private static let raw: [String: Any] = {
        guard let u = url("sprites", "json"), let d = try? Data(contentsOf: u),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return obj
    }()

    /// A plain number stored in the manifest, like "_stalk_w".
    static func number(_ key: String, default def: Double) -> Double { (raw[key] as? NSNumber)?.doubleValue ?? def }

    private static let manifest: [String: [String: Double]] = {
        let obj = raw
        var out: [String: [String: Double]] = [:]
        for (k, v) in obj {
            if let dict = v as? [String: Any] {
                var m: [String: Double] = [:]
                for (kk, vv) in dict { if let n = vv as? NSNumber { m[kk] = n.doubleValue } }
                out[k] = m
            }
        }
        return out
    }()

    /// A sound from Sprites/Sounds, in any common format.
    static func soundURL(_ name: String) -> URL? {
        for ext in ["mp3", "m4a", "wav", "aiff"] { if let u = url(name, ext) { return u } }
        return nil
    }

    static func has(_ name: String) -> Bool { cache[name] != nil || url(name, "png") != nil }

    static func get(_ name: String) -> Sprite {
        if let s = cache[name] { return s }
        guard let u = url(name, "png"), let s = Sprite(url: u, info: manifest[name]) else { fatalError("Kiko: missing sprite \(name).png") }
        cache[name] = s
        return s
    }

    private static var pictures: [String: NSImage] = [:]

    /// A plain picture from Sprites/Art (icons, scenes, game cards, bamboo decorations), or nil if it isn't there.
    static func picture(_ name: String) -> NSImage? {
        if let p = pictures[name] { return p }
        guard let u = url(name, "png"), let img = NSImage(contentsOf: u) else { return nil }
        pictures[name] = img
        return img
    }

    static let walk = (1...6).map { "walk_\($0)" }
    /// The bouncy jog between walking and running (4 frames), when its art is present.
    static let trot: [String] = has("trot_1") ? (1...4).map { "trot_\($0)" } : []
    /// Nose-down sniffing (frames 1-3) and the "found it!" pop-up (4).
    static let sniff: [String] = has("sniff_1") ? (1...4).map { "sniff_\($0)" } : []
    /// Sitting on a window edge swinging her legs (4-frame loop).
    static let swing: [String] = has("swing_1") ? (1...4).map { "swing_\($0)" } : []
    /// Peeking in from the left screen edge: ears, head, wave, smile.
    static let peek: [String] = has("edgepeek_1") ? (1...4).map { "edgepeek_\($0)" } : []

    /// The menu bar glyph for a mood ("kiko", "sleep", "dance", "work") as a template image, with its @2x version.
    static func menuBarIcon(_ mood: String) -> NSImage? {
        guard let u1 = url("menubar_\(mood)", "png"), let rep1 = NSImageRep(contentsOf: u1) else { return nil }
        let size = NSSize(width: CGFloat(rep1.pixelsWide), height: CGFloat(rep1.pixelsHigh))
        let img = NSImage(size: size)
        rep1.size = size
        img.addRepresentation(rep1)
        if let u2 = url("menubar_\(mood)@2x", "png"), let rep2 = NSImageRep(contentsOf: u2) {
            rep2.size = size
            img.addRepresentation(rep2)
        }
        img.isTemplate = true
        return img
    }
    /// The 8-frame gallop when its art is present, else the original 4 frames.
    static let run: [String] = has("run8_1") ? (1...8).map { "run8_\($0)" } : (1...4).map { "run_\($0)" }

    /// The run frame for a stride phase. Phase counts 4 frames per stride, so 8 frames step twice as often.
    static func runFrame(_ phase: Double) -> String {
        run[Int(phase * Double(run.count) / 4) % run.count]
    }
    static let climb = (1...4).map { "climb_\($0)" }

    /// Kiko's dance moves (4-frame loops each). A fresh random order each launch; she changes
    /// move every 8 beats and never repeats the same move back to back.
    static let danceMoves: [String] = ["shuffle", "roof", "twirl", "point", "robot", "floss", "moonwalk",
                                       "breakdance", "baton", "headphones", "conga", "wiggle"]
        .filter { has("dm_\($0)_1") }.shuffled()

    /// The move for a beat (8 beats per move), or nil if the move art isn't there.
    static func danceMove(beat: Int) -> String? {
        danceMoves.isEmpty ? nil : danceMoves[(max(0, beat) / 8) % danceMoves.count]
    }

    /// The frame to show on a beat: one of the 12 moves, else the original 4-frame dance.
    static func danceFrame(beat: Int) -> String {
        guard let move = danceMove(beat: beat) else { return "dance_\(max(0, beat) % 4)" }
        return "dm_\(move)_\(max(0, beat) % 4 + 1)"
    }
}
