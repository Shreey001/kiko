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
        pet.notchLounge = KikoNotch.mode != .off
        pet.callBehavior = .off          // call and mic detection was removed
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
    static func setNotch(_ pet: Pet, _ on: Bool) {
        KikoNotch.mode = on ? (KikoNotch.mode == .off ? .fullScreen : KikoNotch.mode) : .off
        pet.notchLounge = on
    }
    static func setCalls(_ pet: Pet, _ b: CallBehavior) { pet.callBehavior = b; d.set(b.rawValue, forKey: "kiko.calls") }

    static func setWindows(_ pet: Pet, _ on: Bool) {
        pet.windowAdventures = on
        d.set(on, forKey: "kiko.windows")
        if !on { pet.comeHere() }
    }

    // MARK: charging effect

    /// Glow, sparkles and extra bounce for the first minute after plugging in.
    private(set) static var chargeEffect: Bool = UserDefaults.standard.object(forKey: "kiko.chargeEffect") as? Bool ?? true
    static func setChargeEffect(_ on: Bool) { chargeEffect = on; d.set(on, forKey: "kiko.chargeEffect") }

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

/// How Kiko moves: energy, window visits, chattiness, which behaviours are allowed,
/// bedtime and reduced motion. Read live by `Pet`, written by Settings → Movement.
/// Values are cached here so reading them every frame costs nothing.
enum KikoMovement {
    private static var d: UserDefaults { .standard }

    // MARK: energy (how lively she is)

    static let energyLevels: [(String, Double)] = [("Calm", 0.6), ("Normal", 1.0), ("Playful", 1.5)]
    private(set) static var energy: Double = {
        let v = UserDefaults.standard.double(forKey: "kiko.energyLevel")
        return v > 0 ? v : 1.0
    }()
    static func setEnergy(_ v: Double) { energy = v; d.set(v, forKey: "kiko.energyLevel") }

    // MARK: window visits

    static let windowLevels: [(String, Int)] = [("Sometimes", 1), ("Often", 2)]
    private(set) static var windowVisits: Int = {
        let v = UserDefaults.standard.integer(forKey: "kiko.windowVisits")
        return v > 0 ? v : 1
    }()
    static func setWindowVisits(_ v: Int) { windowVisits = v; d.set(v, forKey: "kiko.windowVisits") }

    /// Seconds before she next goes looking for a window to climb, divided by energy.
    static var windowGap: Double {
        let r: ClosedRange<Double> = windowVisits >= 2 ? 120...240 : 240...480
        return Double.random(in: r) / energy
    }

    // MARK: chattiness

    static let chatLevels: [(String, Int)] = [("Silent", 0), ("Quiet", 1), ("Normal", 2), ("Chatty", 3)]
    private(set) static var chat: Int = {
        let v = UserDefaults.standard.object(forKey: "kiko.chat") as? Int
        return v ?? 2
    }()
    static func setChat(_ v: Int) { chat = v; d.set(v, forKey: "kiko.chat") }

    /// Filters an optional, chatty speech line (not alerts, reminders or game scores).
    static func chatter(_ line: String?) -> String? {
        guard let line = line else { return nil }
        switch chat {
        case 0: return nil
        case 1: return Double.random(in: 0..<1) < 0.3 ? line : nil
        case 2: return Double.random(in: 0..<1) < 0.8 ? line : nil
        default: return line
        }
    }

    // MARK: behaviours

    enum Behaviour: String, CaseIterable {
        case climbing, slipping, tailPlay, butterflies, edgePeek, cursor
        var title: String {
            switch self {
            case .climbing: return "Climb her bamboo"
            case .slipping: return "Slip off window edges"
            case .tailPlay: return "Chase her tail and roll over"
            case .butterflies: return "Surprise butterflies"
            case .edgePeek: return "Peek in from the screen edge"
            case .cursor: return "Notice your pointer"
            }
        }
        var hint: String {
            switch self {
            case .climbing: return "Climbs up, naps on the branch, slides down."
            case .slipping: return "Now and then she slips and hangs on."
            case .tailPlay: return "Little bursts of play on the ground."
            case .butterflies: return "A butterfly may appear on its own."
            case .edgePeek: return "Hides at the side of the screen and peeks."
            case .cursor: return "Turns to look and says hello when you come close."
            }
        }
        var key: String { "kiko.b." + rawValue }
    }

    private static var allowedCache: [Behaviour: Bool] = [:]
    static func allows(_ b: Behaviour) -> Bool {
        if let v = allowedCache[b] { return v }
        let v = d.object(forKey: b.key) as? Bool ?? true
        allowedCache[b] = v
        return v
    }
    static func set(_ b: Behaviour, _ on: Bool) { allowedCache[b] = on; d.set(on, forKey: b.key) }

    // MARK: bedtime

    static let bedtimes: [(String, Int)] = [("Early bird", 0), ("Normal", 1), ("Night owl", 2)]
    private(set) static var bedtime: Int = {
        let v = UserDefaults.standard.object(forKey: "kiko.bedtime") as? Int
        return v ?? 1
    }()
    static func setBedtime(_ v: Int) { bedtime = v; d.set(v, forKey: "kiko.bedtime") }

    /// True in the hours she gets drowsy.
    static func isSleepyHour(_ hour: Int) -> Bool {
        switch bedtime {
        case 0: return hour >= 21 || hour < 6
        case 2: return hour >= 1 && hour < 9
        default: return hour >= 23 || hour < 6
        }
    }

    // MARK: reduce motion

    private(set) static var reduceMotionSetting: Bool = UserDefaults.standard.bool(forKey: "kiko.reduceMotion")
    static func setReduceMotion(_ on: Bool) { reduceMotionSetting = on; d.set(on, forKey: "kiko.reduceMotion") }

    /// On when chosen here, or when the Mac's own Accessibility → Reduce motion is on.
    static var reduceMotion: Bool {
        reduceMotionSetting || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}

/// Notch settings (Settings → Notch). Read by Pet when it sets up the notch and its live data.
enum KikoNotch {
    private static var d: UserDefaults { .standard }

    enum Mode: Int, CaseIterable {
        case off = 0, fullScreen = 1, always = 2
        var title: String {
            switch self {
            case .off: return "Off"
            case .fullScreen: return "Full screen only"
            case .always: return "Always"
            }
        }
    }

    /// Older versions saved a plain on/off ("kiko.notch"); on meant full screen only.
    static var mode: Mode {
        get {
            if let v = d.object(forKey: "kiko.notchMode") as? Int, let m = Mode(rawValue: v) { return m }
            return (d.object(forKey: "kiko.notch") as? Bool ?? true) ? .fullScreen : .off
        }
        set {
            d.set(newValue.rawValue, forKey: "kiko.notchMode")
            d.set(newValue != .off, forKey: "kiko.notch")
        }
    }

    private static func flag(_ key: String, _ fallback: Bool) -> Bool { d.object(forKey: key) as? Bool ?? fallback }

    static var hoverToOpen: Bool {
        get { flag("kiko.notch.hover", true) }
        set { d.set(newValue, forKey: "kiko.notch.hover") }
    }
    static var nowPlaying: Bool {
        get { flag("kiko.notch.nowPlaying", true) }
        set { d.set(newValue, forKey: "kiko.notch.nowPlaying") }
    }
    /// Off until you turn it on, because it asks for calendar access.
    static var calendar: Bool {
        get { flag("kiko.notch.calendar", false) }
        set { d.set(newValue, forKey: "kiko.notch.calendar") }
    }
    static var alertPower: Bool {
        get { flag("kiko.notch.alertPower", true) }
        set { d.set(newValue, forKey: "kiko.notch.alertPower") }
    }
    /// Off until you turn it on, because macOS asks for Bluetooth permission.
    static var alertBluetooth: Bool {
        get { flag("kiko.notch.alertBluetooth", false) }
        set { d.set(newValue, forKey: "kiko.notch.alertBluetooth") }
    }
    static var alertNetwork: Bool {
        get { flag("kiko.notch.alertNetwork", true) }
        set { d.set(newValue, forKey: "kiko.notch.alertNetwork") }
    }
}

/// Updates from agents and other apps: how Kiko tells you, and her sounds.
enum KikoUpdates {
    private static var d: UserDefaults { .standard }
    private static func flag(_ key: String, _ fallback: Bool) -> Bool { d.object(forKey: key) as? Bool ?? fallback }

    /// Shorten each update into one line (on-device Apple Intelligence when available).
    static var summaries: Bool {
        get { flag("kiko.updates.summaries", true) }
        set { d.set(newValue, forKey: "kiko.updates.summaries") }
    }
    /// Say updates out loud with a Mac voice. Off: she squeaks instead.
    static var readAloud: Bool {
        get { flag("kiko.updates.readAloud", false) }
        set { d.set(newValue, forKey: "kiko.updates.readAloud") }
    }
    /// The voice identifier for reading aloud (empty = the system default).
    static var voice: String {
        get { d.string(forKey: "kiko.updates.voice") ?? "" }
        set { d.set(newValue, forKey: "kiko.updates.voice") }
    }
    /// Tell me about agent sessions finishing or needing me.
    static var agentAlerts: Bool {
        get { flag("kiko.updates.agents", true) }
        set { d.set(newValue, forKey: "kiko.updates.agents") }
    }
    /// Tell me about other apps' notifications (needs Accessibility).
    static var appAlerts: Bool {
        get { flag("kiko.updates.apps", true) }
        set { d.set(newValue, forKey: "kiko.updates.apps") }
    }
    /// Apps whose notifications Kiko has seen, and the ones switched off.
    static var knownApps: [String] {
        get { d.stringArray(forKey: "kiko.updates.knownApps") ?? [] }
        set { d.set(newValue, forKey: "kiko.updates.knownApps") }
    }
    static var mutedApps: [String] {
        get { d.stringArray(forKey: "kiko.updates.mutedApps") ?? [] }
        set { d.set(newValue, forKey: "kiko.updates.mutedApps") }
    }

    /// When you start your Mac (or wake it after a while): a little hello with the weather,
    /// your next event and anything that came in meanwhile.
    static var startupBrief: Bool {
        get { flag("kiko.updates.startupBrief", true) }
        set { d.set(newValue, forKey: "kiko.updates.startupBrief") }
    }

    /// Kiko's own noises: chirps, purrs, munching, snores.
    static var sounds: Bool {
        get { flag("kiko.sounds", true) }
        set { d.set(newValue, forKey: "kiko.sounds") }
    }
    static var volume: Double {
        get { d.object(forKey: "kiko.sounds.volume") as? Double ?? 0.45 }
        set { d.set(newValue, forKey: "kiko.sounds.volume") }
    }
}
