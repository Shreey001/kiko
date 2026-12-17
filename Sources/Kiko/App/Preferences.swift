import AppKit
import ServiceManagement

/// Every setting Kiko keeps, read and written in one place so the menu,
/// Kiko Home and the Settings window always agree. Each setter changes Kiko
/// right away and saves the choice for next launch.
enum KikoPrefs {
    static let sizes: [(String, CGFloat)] = [("Extra small", 70), ("Small", 95), ("Medium", 130), ("Large", 170)]

    private static var d: UserDefaults { .standard }

    /// Loads saved choices into a freshly made pet.
    static func load(into pet: Pet) {
        pet.wander = d.object(forKey: "kiko.wander") as? Bool ?? true
        pet.stayIdle = d.object(forKey: "kiko.stayIdle") as? Bool ?? false
        pet.windowAdventures = d.object(forKey: "kiko.windows") as? Bool ?? true
        pet.festivals = d.object(forKey: "kiko.festivals") as? Bool ?? true
        pet.musicDances = d.object(forKey: "kiko.music") as? Bool ?? true
        pet.snowEnabled = d.object(forKey: "kiko.snow") as? Bool ?? false
        pet.notchLounge = d.object(forKey: "kiko.notch") as? Bool ?? true
        pet.callBehavior = CallBehavior(rawValue: d.string(forKey: "kiko.calls") ?? "") ?? .quiet
    }

    static var savedSize: CGFloat {
        let v = d.double(forKey: "kiko.size")
        return v > 0 ? CGFloat(v) : 130
    }

    static func setSize(_ pet: Pet, _ v: CGFloat) { pet.setSize(v); d.set(Double(v), forKey: "kiko.size") }
    static func setWander(_ pet: Pet, _ on: Bool) { pet.wander = on; d.set(on, forKey: "kiko.wander") }
    static func setStayIdle(_ pet: Pet, _ on: Bool) { pet.stayIdle = on; d.set(on, forKey: "kiko.stayIdle") }
    static func setFestivals(_ pet: Pet, _ on: Bool) { pet.festivals = on; d.set(on, forKey: "kiko.festivals") }
    static func setMusic(_ pet: Pet, _ on: Bool) { pet.musicDances = on; d.set(on, forKey: "kiko.music") }
    static func setSnow(_ pet: Pet, _ on: Bool) { pet.snowEnabled = on; d.set(on, forKey: "kiko.snow") }
    static func setNotch(_ pet: Pet, _ on: Bool) { pet.notchLounge = on; d.set(on, forKey: "kiko.notch") }
    static func setCalls(_ pet: Pet, _ b: CallBehavior) { pet.callBehavior = b; d.set(b.rawValue, forKey: "kiko.calls") }

    static func setWindows(_ pet: Pet, _ on: Bool) {
        pet.windowAdventures = on
        d.set(on, forKey: "kiko.windows")
        if !on { pet.comeHere() }
    }

    // MARK: launch at login

    static var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns the state it ended up in (registering can fail when Kiko isn't in Applications).
    @discardableResult
    static func setLaunchAtLogin(_ on: Bool) -> Bool {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Kiko: launch at login change failed: \(error.localizedDescription)")
        }
        return launchAtLogin
    }
}
