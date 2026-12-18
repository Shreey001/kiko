import AppKit
import QuartzCore

/// The little things Kiko does, counted for today and for all time.
struct KikoCounters: Codable {
    var steps = 0
    var windowVisits = 0
    var naps = 0
    var snacks = 0
    var pets = 0
    var games = 0
    var gameWins = 0
    var climbs = 0
    var dances = 0
    var meetings = 0
    var laserCatches = 0
    var butterflyCatches = 0
    var seconds: Double = 0

    init() {}

    /// Decode with defaults so adding a counter later doesn't wipe saved stats.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        steps = try c.decodeIfPresent(Int.self, forKey: .steps) ?? 0
        windowVisits = try c.decodeIfPresent(Int.self, forKey: .windowVisits) ?? 0
        naps = try c.decodeIfPresent(Int.self, forKey: .naps) ?? 0
        snacks = try c.decodeIfPresent(Int.self, forKey: .snacks) ?? 0
        pets = try c.decodeIfPresent(Int.self, forKey: .pets) ?? 0
        games = try c.decodeIfPresent(Int.self, forKey: .games) ?? 0
        gameWins = try c.decodeIfPresent(Int.self, forKey: .gameWins) ?? 0
        climbs = try c.decodeIfPresent(Int.self, forKey: .climbs) ?? 0
        dances = try c.decodeIfPresent(Int.self, forKey: .dances) ?? 0
        meetings = try c.decodeIfPresent(Int.self, forKey: .meetings) ?? 0
        laserCatches = try c.decodeIfPresent(Int.self, forKey: .laserCatches) ?? 0
        butterflyCatches = try c.decodeIfPresent(Int.self, forKey: .butterflyCatches) ?? 0
        seconds = try c.decodeIfPresent(Double.self, forKey: .seconds) ?? 0
    }
}

/// Kiko's needs (0...100), how much bamboo has grown, and her activity journal.
/// Saved between launches.
struct Stats {
    var hunger: Double = 20
    var joy: Double = 70
    var energy: Double = 80
    var bamboo: Int = 0

    var today = KikoCounters()
    var lifetime = KikoCounters()
    /// "2026-12-13": the day `today` belongs to, so the journal resets at midnight.
    var day = ""
    var firstDay = ""

    static func load() -> Stats {
        let d = UserDefaults.standard
        var s = Stats()
        if d.object(forKey: "kiko.hunger") != nil {
            s.hunger = d.double(forKey: "kiko.hunger")
            s.joy = d.double(forKey: "kiko.joy")
            s.energy = d.double(forKey: "kiko.energy")
            s.bamboo = d.integer(forKey: "kiko.bamboo")
        }
        if let data = d.data(forKey: "kiko.today"), let c = try? JSONDecoder().decode(KikoCounters.self, from: data) { s.today = c }
        if let data = d.data(forKey: "kiko.lifetime"), let c = try? JSONDecoder().decode(KikoCounters.self, from: data) { s.lifetime = c }
        s.day = d.string(forKey: "kiko.today.day") ?? ""
        s.firstDay = d.string(forKey: "kiko.first.day") ?? ""
        let start = Stats.dayKey()
        if s.firstDay.isEmpty { s.firstDay = start }
        if s.day != start { s.day = start; s.today = KikoCounters() }
        return s
    }

    func save() {
        let d = UserDefaults.standard
        d.set(hunger, forKey: "kiko.hunger"); d.set(joy, forKey: "kiko.joy")
        d.set(energy, forKey: "kiko.energy"); d.set(bamboo, forKey: "kiko.bamboo")
        if let data = try? JSONEncoder().encode(today) { d.set(data, forKey: "kiko.today") }
        if let data = try? JSONEncoder().encode(lifetime) { d.set(data, forKey: "kiko.lifetime") }
        d.set(day, forKey: "kiko.today.day")
        d.set(firstDay, forKey: "kiko.first.day")
    }

    mutating func clamp() {
        hunger = min(100, max(0, hunger)); joy = min(100, max(0, joy)); energy = min(100, max(0, energy))
    }

    mutating func bump(_ key: WritableKeyPath<KikoCounters, Int>, by n: Int = 1) {
        today[keyPath: key] += n
        lifetime[keyPath: key] += n
    }

    mutating func addTime(_ seconds: Double) {
        today.seconds += seconds
        lifetime.seconds += seconds
    }

    mutating func newDayIfNeeded() -> Bool {
        let start = Stats.dayKey()
        guard day != start else { return false }
        day = start
        today = KikoCounters()
        return true
    }

    static func dayKey(_ date: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// Animation pace setting (Calm / Normal / Bouncy): a global multiplier on
/// pose-cycle rates (leg cycles, act frame rates, blink/sway timing, dance
/// beat, notch cycles). Movement speeds themselves are unchanged.
enum KikoPace {
    static let values: [(String, Double)] = [("Calm", 0.7), ("Normal", 1.0), ("Bouncy", 1.4)]
    static var multiplier: Double {
        let v = UserDefaults.standard.double(forKey: "kiko.pace")
        return v > 0 ? min(1.6, max(0.6, v)) : 1.0
    }
    static func set(_ v: Double) { UserDefaults.standard.set(v, forKey: "kiko.pace") }
}

/// Something Kiko can stand on: the bottom of the screen, or the top edge of a window.
struct Ledge: Equatable {
    var window: CGWindowID?      // nil = the ground
    var minX: CGFloat
    var maxX: CGFloat
    var y: CGFloat
    var leftX: CGFloat            // the window's left edge, to follow it when it moves
}

final class Pet {
    enum Mode { case idle, walk, hop, fall, climb, branch, slide, peek, peekOver, sleep, act, held, hidden, game, hiding, hang, tug, ball, dance, laser, butterfly, typing }

    let window: NSPanel
    let view: PetView
    let bamboo = Bamboo()
    let food = Food()
    let weather = Weather()
    let leafGame = LeafGame()
    let tugGame = TugGame()
    let laserGame = LaserGame()
    let butterflyGame = ButterflyGame()
    let notch = NotchBar()
    // Live data for the notch (Settings → Notch).
    let nowPlaying = NowPlaying()
    let systemEvents = SystemEvents()
    let calendar = KikoCalendar()
    private var remindedEvents = Set<String>()
    private var lastCalendarRefresh: Double = -1000
    private(set) var stats = Stats.load()
    private(set) var power = PowerState.read()
    var wander = true
    /// When false, Kiko stays on the bottom of the screen and never climbs onto windows.
    var windowAdventures = true
    /// Festive effects and greetings (Christmas, New Year, Thanksgiving, Red Panda Day).
    var festivals = true
    /// Snow effects are opt-in (Settings): off by default, so neither real
    /// snowy weather nor winter season produces snowfall until enabled.
    /// (Explicit Test Lab snow still shows.) Turning it off clears falling snow.
    var snowEnabled = false {
        didSet {
            if snowEnabled != oldValue {
                UserDefaults.standard.set(snowEnabled, forKey: "kiko.snow")
                if !snowEnabled {
                    particles.removeAll { $0.kind == .snow }
                    view.particles = particles
                }
            }
        }
    }
    /// Dance when any app is playing audio.
    var musicDances = true
    /// In fullscreen: wait in a little notch at the top instead of disappearing,
    /// and show alerts there so nothing is missed.
    var notchLounge = true {
        didSet { if notchLounge != oldValue { syncNotch() } }
    }
    /// Idle-here mode: she stays put at her current/drop spot and just sits
    /// reacting (idle sequencer, blinks, micro-actions) instead of wandering off.
    var stayIdle = false {
        didSet {
            guard stayIdle != oldValue else { return }
            UserDefaults.standard.set(stayIdle, forKey: "kiko.stayIdle")
            if stayIdle {
                if mode == .walk { enterIdleHere() }
            } else if mode == .idle {
                idle()
            }
        }
    }
    /// What to do while the microphone or camera is in use.
    var callBehavior: CallBehavior = .quiet {
        didSet { if callBehavior != oldValue { callBehaviorChanged() } }
    }

    /// Energy only comes from food. Below this she just sits and asks to be fed.
    private static let tiredLevel: Double = 15
    var tooTired: Bool { stats.energy < Pet.tiredLevel }
    private var nextFeedMeLine: Double = 0
    private var festival: Festival? { testFestival ?? (festivals ? Moments.festival() : nil) }

    // Test lab: pretend values, so every feature can be tried right away
    var testLook: Look?
    var testSky: Weather.Sky?
    var testFestival: Festival?
    private var forceBranch: Bool?
    /// Kiko's look: from the real battery, unless the test lab is pretending.
    /// The charged glow only lasts the first minute after plugging in (and can be off in Settings).
    var look: Look {
        if let t = testLook { return t }
        let l = power.look
        if l == .charged { return KikoPrefs.chargeEffect && clock - chargeStartedAt < 60 ? .charged : .normal }
        return l
    }
    private var chargeStartedAt: Double = -1000
    private var sky: Weather.Sky? {
        if let testSky { return testSky }
        // Real snowy weather only counts when snow effects are turned on.
        if weather.sky == .snow && !snowEnabled { return nil }
        return weather.sky
    }

    private(set) var mode: Mode = .idle
    private var foot = CGPoint.zero                  // bottom-centre of Kiko, screen coordinates
    private var ledge = Ledge(window: nil, minX: 0, maxX: 0, y: 0, leftX: 0)
    private var pose = "desk_sit"
    private var until: Double = 0
    private var then: (() -> Void)?
    private var facingLeft = false

    // walking
    private var targetX: CGFloat = 0
    private var speed: CGFloat = 70
    /// Signed horizontal velocity in walk mode: negative = left, positive = right.
    /// Keeping the sign lets a change of direction decelerate through zero
    /// and accelerate back instead of instantly reversing at full speed.
    private var walkSpeedCur: CGFloat = 0
    private var chaseVelocity: CGFloat = 0
    private var climbPhase: Double = 0
    private var walkPhase: Double = 0
    private var running = false
    /// Medium-distance walks use the bouncy trot instead of the plain walk.
    private var trotting = false
    // presentation smoothing for lift/tilt/shake (targets can jump between modes)
    private var smoothLift: CGFloat = 0
    private var smoothTilt: CGFloat = 0
    private var smoothShake: CGFloat = 0
    // hopping
    private var hopFrom = CGPoint.zero, hopTo = CGPoint.zero, hopT: Double = 0, hopDur: Double = 0.8
    private var hopLedge: Ledge?
    private var hopTookOff = false
    // falling & sliding
    private var vy: CGFloat = 0
    private var slideSpeed: CGFloat = 70
    // peeking over a window's top edge: 0 = tucked down, 1 = fully up
    private var peekSmooth: CGFloat = 0
    // spring-driven squash & stretch (sy = 1 + squash)
    private var squash: CGFloat = 0
    private var squashV: CGFloat = 0
    // idle blink & tail sway timing
    private var nextBlinkAt: Double = 3.0, blinkUntil: Double = 0
    private var nextSwayAt: Double = 6.5, swayUntil: Double = 0
    // idle fidgets (ear twitch / glance / weight shift) and micro-actions
    private var nextFidgetAt: Double = 0, fidgetUntil: Double = 0, fidgetStart: Double = 0
    private var fidgetKind = 0
    private var fidgetDir: CGFloat = 1
    private var nextMicroActAt: Double = 0
    // Anchor-based idle sequencer (20-frame sheet): micro-fidgets every
    // few seconds, breathing/drowsiness every 8-15s, rare behavioral
    // reactions every 20-30s — always returning to the neutral anchor.
    private var idleSeqQueue: [(frame: String, until: Double)] = []
    private var nextMicroSeqAt: Double = 0
    private var nextBreathSeqAt: Double = 0
    private var nextBehavSeqAt: Double = 0
    // cursor curiosity & idle tracking
    private var idleEnteredAt: Double = 0, lastCursorReact: Double = -10, wasPeeringDown = false
    // riding a window
    private var lostWindowChecks = 0
    // flip-book animation for the current act: frames shown in turn, `animRate` per second
    private var anim: [String] = []
    private var animRate: Double = 3
    private var actStart: Double = 0
    private var spinning = false
    private var animOnce = false                      // one-shot animation: play once, hold the last frame
    private var snapFadeStart: Double = -1             // fading back in after being put back on the ground
    private var fallingAsleep = false                 // dozing off before curling up
    private var nextWindowTripAt: Double = 0          // when she next goes looking for a window
    private var nextButterflyAt: Double = 0           // earliest time a surprise butterfly may appear
    private var momentUsedAt: [String: Double] = [:]  // when each little moment last played
    private var lastMicroAct = ""
    private var motionScale: CGFloat = 1              // 1, or lower with Reduce motion
    private var shiverUntil: Double = 0, nextShiverAt: Double = 0
    private var dancePattern: [Int] = [0, 1, 2, 3]
    private var dancePatternBar = -1
    private var danceTravelLeft = false
    // peeking over a window edge, hanging from one, tug of war
    private var peekStart: Double = 0
    private var hangStart: Double = 0
    private var tugStartX: CGFloat = 0, tugStartTime: Double = 0, tugGrabbed = false
    // thrown: she curls into a ball and bounces around the screen
    private var ballC = CGPoint.zero, ballV = CGVector(dx: 0, dy: 0), ballRot: CGFloat = 0
    private var ballStart: Double = 0, ballStill: Double = 0, ballBounces = 0
    private var ballSprite: String { Sprites.has("roll") ? "roll" : "life_curl" }
    // hide and seek
    private var hideEdgeX: CGFloat = 0, hideFlip = false, hideStarted: Double = 0, nextWiggle: Double = 0
    // stroking
    private var strokeLastX: CGFloat = 0, strokeDir: CGFloat = 0, strokeTurns: [Double] = []
    private var purrUntil: Double = 0
    // particles and moments
    private var particles: [Particle] = []
    private var emitCarry: [Particle.Kind: Double] = [:]
    private var lastSky: Weather.Sky?
    private var quiet = false                        // a fullscreen app or presentation is showing
    private var quietOverrideUntil: Double = 0
    private var lastUnquietAt: Date = .distantPast
    /// Wall-clock time of the last animation frame, so a stalled display link can be noticed.
    private var lastFrameWall = CACurrentMediaTime()
    /// When a full-screen window was first seen, so a desktop swipe's brief flicker doesn't hide her.
    private var fullscreenSeenAt: Double?
    /// When the full-screen window went away, so swiping from one full-screen app to another
    /// (a moment with no full-screen window) doesn't drop the notch.
    private var fullscreenGoneAt: Double?
    private var spaceObserver: NSObjectProtocol?
    // Updates from agents and other apps
    let appWatcher = AppNotificationWatcher()
    private var newsQueue: [NewsItem] = []
    private var newsBusyUntil: Double = 0
    private var wasAway = false
    private var nextSnoreAt: Double = 0
    // Cursor resting near her: she pads over to see what it is.
    private var cursorLastPos = CGPoint.zero
    private var cursorStillSince: Double = 0
    private var lastCursorVisit: Double = -999
    private var cursorVisitedPos = CGPoint(x: -1, y: -1)
    private var sleptAt: Date?
    private var lastHealAt: CFTimeInterval = 0

    // music and calls
    private(set) var meeting = false                 // mic or camera in use: be quiet
    private var meetingHidden = false                // ... and hidden, if that's the setting
    private var testMeeting = false                  // Test lab: pretend a call is happening
    private var ignoredOutput: Set<pid_t> = []       // processes that were already making sound at launch
    private var ignoredInput: Set<pid_t> = []        // processes that already held the mic at launch
    private var cameraBaseline = false               // camera was already on when Kiko started
    private var musicSince: Date?
    /// While a song plays she dances in stints, with breaks of normal life in between (about half the time).
    private var danceStintEnds: Date?
    private var nextMusicDanceAt: Date?
    private var songLastPlayingAt = Date.distantPast
    private var wokeForMusic = false              // she already got up once for this music session
    private var silentSince: Date?
    private var callSince: Date?
    private var callEndSince: Date?
    private var danceSnoozeUntil = Date.distantPast
    private var dancing = false
    private var danceStartedAt: Double = 0
    private var manualDance = false

    // laser pointer toy
    private var laserBubbleUntil: Double = 0
    // butterfly toy
    private var butterflyBubbleUntil: Double = 0
    private var nextPounceAt: Double = 0
    // typing reactions (real keystrokes, counted only — text is never read)
    private var typingEnteredAt: Double = 0
    private var lastTypingAt: Double = -10
    private var typingStep = 0
    private var keyTimes: [Double] = []
    private var typingDemoTimer: Timer?
    private var stepCarry: Double = 0

    private var sleptForIdle = false
    private var bambooTrip = false
    private var bambooShowUntil: Double = 0
    private var holdingApple = false
    private var hiddenUntil: Date?

    private var clock: Double = 0
    private var paceNow: Double = 1
    private var last = CACurrentMediaTime()
    private var slowClock: Double = 0, saveClock: Double = 0
    private let frames = FrameDriver()
    private var quietTimer: Timer?
    private var mediaTimer: Timer?
    private var activity: NSObjectProtocol?

    var unit: CGFloat { view.unit }
    var isHidden: Bool { mode == .hidden }
    var laserRunning: Bool { laserGame.running }
    var butterflyRunning: Bool { butterflyGame.running }

    /// Rolls the journal over to a new day before the stats card reads it.
    func refreshStatsDay() {
        if stats.newDayIfNeeded() { stats.save() }
    }
    private var W: CGFloat { window.frame.width }

    init(unit: CGFloat) {
        view = PetView(frame: .zero)
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)   // above the bamboo and food
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]       // never over fullscreen apps
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.contentView = view
        setSize(unit)

        view.onClick = { [weak self] n in self?.clicked(n) }
        view.onDragStart = { [weak self] in self?.grabbed() }
        view.onDrag = { [weak self] d in self?.dragged(d) }
        view.onDragEnd = { [weak self] v in self?.dropped(v) }
        leafGame.onFinish = { [weak self] you, kiko in self?.leafGameOver(you: you, kiko: kiko) }

        ledge = ground
        foot = CGPoint(x: area.midX, y: ledge.y)
        place()
    }

    func start() {
        bamboo.show()
        window.orderFrontRegardless()
        appWatcher.onBanner = { [weak self] b in
            let text = b.body.isEmpty ? b.title : b.body
            self?.incoming(NewsItem(source: b.app, detail: b.body.isEmpty ? nil : b.title, text: text, short: text,
                                    needsYou: false, fromAgent: false))
        }
        appWatcher.start()
        // A little brief right after you start your Mac (Kiko opens at login), and after waking it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 9) { [weak self] in self?.brief(waking: false) }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sleptAt = Date()
        }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self = self, let t = self.sleptAt, Date().timeIntervalSince(t) > 20 * 60 else { return }
            self.sleptAt = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.brief(waking: true) }
        }
        // Mini Kiko in the notch eats on her own; count it like a real snack.
        notch.onSnack = { [weak self] in self?.notchSnack() }
        // Clicked notch card: live stats plus Apple/Bamboo feeding.
        notch.statsProvider = { [weak self] in self?.stats ?? Stats() }
        notch.onFeed = { [weak self] kind in self?.feedNotch(kind) }
        notch.nowPlaying = nowPlaying
        notch.onDance = { [weak self] on in
            guard let self = self else { return }
            if on { if self.mode != .dance { self.dance() } } else { self.stopDance() }
        }
        notch.infoProvider = { [weak self] in self?.notchInfo() ?? NotchBar.Info() }
        nowPlaying.onChange = { [weak self] t in self?.notch.setTrack(t.hasSong ? t : nil) }
        calendar.onChange = { [weak self] e in self?.notch.setNextEvent(e) }
        systemEvents.onEvent = { [weak self] e in self?.systemEvent(e) }
        applyNotchSettings()
        weather.refreshIfNeeded()
        act("desk_wave", say: "hi, i'm kiko 🎋", for: 3) { [weak self] in self?.idle() }
        nextReactAt = clock + .random(in: 10...15)     // say hi, then go for a walk

        // Keep the run loop from coalescing her frames into a slideshow.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Kiko animation")
        last = CACurrentMediaTime()
        frames.start(for: view) { [weak self] now in self?.tick(at: now) }

        // Fullscreen changes need to be caught promptly, even if the display link
        // slows down while another app takes over the screen.
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.checkFullscreen() }
        RunLoop.main.add(t, forMode: .common)
        quietTimer = t

        // Swiping between desktops can leave her window off screen or her frame clock paused.
        // Re-check right after the swipe settles, and again a moment later.
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            NowPlaying.log("space changed: quiet=\(self?.quiet ?? false) mode=\(String(describing: self?.mode))")
            for delay in [0.35, 1.2] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self?.reassertAfterSpaceChange() }
            }
        }

        // Music and calls are checked once a second. Remember what was already
        // making noise at launch, so an always-open audio device (or a virtual
        // meeting app) doesn't keep her dancing or hiding forever.
        ignoredOutput = MediaUse.outputUsers()
        let m = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.checkMedia() }
        RunLoop.main.add(m, forMode: .common)
        mediaTimer = m
    }

    func stop() {
        frames.stop()
        nowPlaying.stop()
        systemEvents.stop()
        calendar.stop()
        typingDemoTimer?.invalidate()
        notch.hide()
        quietTimer?.invalidate()
        quietTimer = nil
        if let o = spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(o); spaceObserver = nil }
        mediaTimer?.invalidate()
        mediaTimer = nil
        if let activity = activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
        stats.save()
    }

    func setSize(_ u: CGFloat) {
        view.unit = u
        view.baseline = u * 1.4                 // room for dangling legs, hanging and tails below the edge
        let w = u * 2.5, h = view.baseline + u * 1.75 + PetView.bubbleSpace
        window.setFrame(NSRect(x: window.frame.minX, y: window.frame.minY, width: w, height: h), display: true)
        view.frame = NSRect(x: 0, y: 0, width: w, height: h)
        bamboo.layout(area: area, unit: u, growth: stats.bamboo)
    }

    // MARK: geometry

    private var screen: NSScreen {
        NSScreen.screens.first { $0.frame.contains(CGPoint(x: foot.x, y: foot.y + 10)) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
    private var mouseScreen: NSScreen {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? screen
    }
    private var area: CGRect { screen.visibleFrame }

    private var ground: Ledge {
        let a = area
        return Ledge(window: nil, minX: a.minX + unit * 0.45, maxX: bamboo.stalkX - unit * 0.6, y: a.minY, leftX: 0)
    }

    private func place() {
        window.setFrameOrigin(CGPoint(x: foot.x - W / 2, y: foot.y - view.baseline))
    }

    // MARK: other apps' windows

    private static let skipOwners: Set<String> = ["Window Server", "Dock", "Control Center", "Notification Center",
                                                  "Spotlight", "SystemUIServer", "Screenshot", "WindowManager"]

    /// Visible normal windows of other apps, frontmost first, with how much of each is covered at its top edge.
    private func appWindows() -> [(id: CGWindowID, rect: CGRect, topCovered: Bool)] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        let me = ProcessInfo.processInfo.processIdentifier
        var front: [CGRect] = []
        var out: [(CGWindowID, CGRect, Bool)] = []
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? Int32) != me,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let r = cocoaRect(info) else { continue }
            let alpha = (info[kCGWindowAlpha as String] as? Double) ?? 1
            let owner = (info[kCGWindowOwnerName as String] as? String) ?? ""
            if alpha < 0.1 || Pet.skipOwners.contains(owner) || r.width < 120 || r.height < 80 { continue }
            let topMid = CGPoint(x: r.midX, y: r.maxY - 3)
            out.append((id, r, front.contains(where: { $0.contains(topMid) })))
            front.append(r)
        }
        return out
    }

    /// Top edges of other apps' windows that Kiko could stand on, frontmost first.
    private func windowLedges() -> [Ledge] {
        guard windowAdventures else { return [] }
        let a = area
        var out: [Ledge] = []
        for w in appWindows() where !w.topCovered {
            let r = w.rect
            // Allow windows dragged right up to the top of the screen (the
            // topMid containment below already keeps the top edge on the
            // visible frame). Previously a Kiko-height margin at the top
            // made any window moved high up off-limits. While she stands on
            // a high ledge her window is raised above the menu bar (see
            // tick), so she stays visible instead of hiding behind it.
            if r.width > unit * 2.2, r.height > 120, r.maxY > a.minY + unit * 0.45,
               a.contains(CGPoint(x: r.midX, y: r.maxY - 3)) {
                out.append(Ledge(window: w.id, minX: r.minX + unit * 0.5, maxX: r.maxX - unit * 0.5, y: r.maxY, leftX: r.minX))
            }
            if out.count == 5 { break }
        }
        return out
    }

    /// Where that window is right now, or nil if it's closed, minimised or on another Space.
    private func currentRect(of id: CGWindowID) -> CGRect? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let info = list.first(where: { ($0[kCGWindowNumber as String] as? CGWindowID) == id }) else { return nil }
        return cocoaRect(info)
    }

    private func cocoaRect(_ info: [String: Any]) -> CGRect? {
        guard let b = info[kCGWindowBounds as String] as? NSDictionary,
              let r = CGRect(dictionaryRepresentation: b as CFDictionary),
              let mainH = NSScreen.screens.first?.frame.height else { return nil }
        return CGRect(x: r.minX, y: mainH - r.maxY, width: r.width, height: r.height)
    }

    /// True when a window covers Kiko's whole screen: a fullscreen app, video or presentation.
    private func fullscreenShowing() -> Bool {
        let f = screen.frame
        return appWindows().contains { abs($0.rect.width - f.width) < 2 && abs($0.rect.height - f.height) < 2 && abs($0.rect.minX - f.minX) < 2 }
    }

    /// Where something falling at x lands between two heights: the first window top it passes, or the ground.
    private func landing(x: CGFloat, from top: CGFloat, to bottom: CGFloat) -> Ledge? {
        let hits = windowLedges().filter { x >= $0.minX - unit * 0.5 && x <= $0.maxX + unit * 0.5 && $0.y <= top + 1 && $0.y >= bottom }
        if let best = hits.max(by: { $0.y < $1.y }) { return best }
        return bottom <= ground.y ? ground : nil
    }

    // MARK: modes

    private func enter(_ m: Mode, for secs: Double, pose p: String, say: String?, then next: (() -> Void)?) {
        if m != .dance, dancing { dancing = false; manualDance = false }
        let prev = mode
        mode = m
        strolling = false
        pose = p
        view.bubble = say
        until = clock + secs
        then = next
        if m == .idle {
            idleEnteredAt = clock
            nextFidgetAt = clock + Double.random(in: 2.5...5.5)
            nextMicroActAt = clock + Double.random(in: 3...6)
            nextMicroSeqAt = clock + Double.random(in: 2...4) / KikoPace.multiplier
            nextBreathSeqAt = clock + Double.random(in: 8...15) / KikoPace.multiplier
            nextBehavSeqAt = clock + Double.random(in: 20...30) / KikoPace.multiplier
            idleSeqQueue = []
            wasPeeringDown = false
            if prev == .act || prev == .sleep || prev == .branch, abs(squash) < 0.03 { triggerSquash(-0.04) }
        }
    }

    private func act(_ p: String, say: String?, for secs: Double, then next: (() -> Void)? = nil) {
        switch p {
        case "habit_yawn", "sleepy", "mood_tired": noise(.yawn)
        case "mood_purr", "play_hug": noise(.purr)
        case "life_startled", "shock": noise(.startled)
        case "life_eat": noise(.munch)
        case "desk_wave", "laugh": if Double.random(in: 0..<1) < 0.6 { noise(.chirp) }
        case "turn_front": if Double.random(in: 0..<1) < 0.25 { noise(.chirp) }
        default: break
        }
        // Generated multi-frame cycles for formerly static poses.
        if p == "desk_wave" && Sprites.has("wave_1") {
            actAnim((1...6).map { "wave_\($0)" }, rate: 2.6, say: say, for: secs, then: next)
            return
        }
        if p == "habit_yawn" && Sprites.has("yawn_1") {
            actAnim((1...4).map { "yawn_\($0)" }, rate: 1.6, once: true, say: say, for: secs, then: next)
            return
        }
        if p == "habit_scratch" && Sprites.has("scratch_1") {
            actAnim((1...4).map { "scratch_\($0)" }, rate: 2.2, say: say, for: secs, then: next)
            return
        }
        if p == "desk_stretch" && Sprites.has("stretch_1") {
            actAnim((1...4).map { "stretch_\($0)" }, rate: 1.6, once: true, say: say, for: secs, then: next)
            return
        }
        if p == "mood_purr" && Sprites.has("purr_1") {
            actAnim((1...4).map { "purr_\($0)" }, rate: 1.8, say: say, for: secs, then: next)
            return
        }
        if p == "sneeze" && Sprites.has("sneeze_1") {
            actAnim((1...4).map { "sneeze_\($0)" }, rate: 2.4, once: true, say: say, for: secs, then: next)
            return
        }
        if p == "shock" && Sprites.has("shock_1") {
            triggerSquash(0.11, vel: 0.35)
            actAnim((1...4).map { "shock_\($0)" }, rate: 2.2, once: true, say: say, for: secs, then: next)
            return
        }
        if p == "laugh" && Sprites.has("laugh_1") {
            actAnim((1...4).map { "laugh_\($0)" }, rate: 2.0, say: say, for: secs, then: next)
            return
        }
        if p == "grumpy" && Sprites.has("grumpy_1") {
            actAnim((1...4).map { "grumpy_\($0)" }, rate: 1.8, once: true, say: say, for: secs, then: next)
            return
        }
        if p == "sleepy" && Sprites.has("sleepy_1") {
            actAnim((1...4).map { "sleepy_\($0)" }, rate: 1.6, once: true, say: say, for: secs, then: next)
            return
        }
        if p == "turn_front" && Sprites.has("talk_1") {
            // Talking: mouth moves, a little head tilt and paw, the odd happy blink.
            actAnim(["talk_1", "talk_2", "talk_3", "talk_2", "talk_1", "talk_4"], rate: 3.0, say: say, for: secs, then: next)
            return
        }
        if p == "habit_look" && Sprites.has("idle_look_left") {
            // Looks one way, blinks, looks the other way, flicks her tail: real frames
            // instead of mirroring her whole body back and forth.
            let frames = Bool.random() ? ["idle_look_left", "idle_blink", "idle_look_right", "idle_tail"]
                                       : ["idle_look_right", "idle_blink", "idle_look_left", "idle_tail"]
            actAnim(frames, rate: 1.4, once: true, say: say, for: max(secs, 2.4), then: next)
            return
        }
        if p == "life_eat" && Sprites.has("life_eat_2") {
            actAnim(["life_eat", "life_eat_2"], rate: 1.35, say: say, for: secs, then: next)
            return
        }
        anim = []
        animOnce = false
        spinning = false
        actStart = clock
        if p == "life_startled" { triggerSquash(0.11, vel: 0.35) }
        else if p == "play_up" { triggerSquash(0.07, vel: 0.25) }
        else if p == "play_back" || p == "play_hug" { triggerSquash(-0.07) }
        else if abs(squash) < 0.03 { triggerSquash(-0.045) }
        enter(.act, for: secs, pose: p, say: say, then: next)
    }

    private func triggerSquash(_ s: CGFloat, vel: CGFloat = 0) {
        squash = s
        squashV = vel
    }

    private func stepSpring(_ dt: Double) {
        let steps = max(1, Int(ceil(dt / 0.016)))
        let h = CGFloat(dt) / CGFloat(steps)
        for _ in 0..<steps {
            let accel = -165 * squash - 16 * squashV
            squashV += accel * h
            squash += squashV * h
        }
        if abs(squash) < 0.0005 && abs(squashV) < 0.002 { squash = 0; squashV = 0 }
    }

    private func startSlide(say: String? = nil) {
        slideSpeed = 75
        mode = .slide
        if let say = say { view.bubble = say }
    }

    /// Like `act`, but flips through several frames.
    private func actAnim(_ frames: [String], rate: Double, once: Bool = false, say: String?, for secs: Double, then next: (() -> Void)? = nil) {
        anim = frames
        animOnce = once
        animRate = rate * KikoPace.multiplier
        spinning = false
        actStart = clock
        enter(.act, for: secs, pose: frames[0], say: say, then: next)
    }

    /// Sit down right here and stay: cancel any walk, keep the current
    /// ledge/position, and settle into a long idle (reactions keep firing).
    private func enterIdleHere() {
        walkSpeedCur = 0
        strolling = false
        then = nil
        enter(.idle, for: 9999, pose: restPose(), say: nil, then: nil)
    }

    /// Most of the time she is out walking or running. Little reactions come
    /// around every 10–15 s, and she stops right where she happens to be for them.
    private func idle() {
        anim = []
        if meeting { meetingIdle(); return }
        if stayIdle {
            // Stay-put mode: sit here (wherever she was dropped / left) and
            // just react — the idle sequencer runs in tick while settled.
            enterIdleHere()
            return
        }
        if reacting {
            // The reaction just ended: start a fresh, unhurried roaming gap.
            reacting = false
            nextReactAt = clock + .random(in: 12...20) / KikoMovement.energy
            if wander { stroll() } else { settle() }
            return
        }
        if clock < nextReactAt {
            if wander { stroll() } else { settle() }
            return
        }
        reacting = true
        decide()
    }

    /// One walking leg: head for a random spot on the current ledge (sometimes
    /// at a run), then carry on roaming from wherever she ends up.
    private func stroll() {
        let margin = unit * 0.6
        let lo = ledge.minX + margin, hi = ledge.maxX - margin
        guard hi - lo > unit * 0.8 else { settle(); return }
        let reach = ledge.window == nil ? unit * 6 : unit * 3
        var tx = foot.x + CGFloat.random(in: -reach...reach)
        if abs(tx - foot.x) < unit * 1.2 {
            tx = tx < foot.x ? foot.x - unit * 1.2 : foot.x + unit * 1.2   // a real leg, not a fidget
        }
        if tx < lo || tx > hi { tx = CGFloat.random(in: lo...hi) }
        tx = min(max(tx, lo), hi)
        guard abs(tx - foot.x) > unit * 0.35 else { settle(); return }
        // Red pandas mostly amble; a run is a treat (more often when charged or Playful).
        let runChance: Double = min(0.6, (look == .charged ? 0.3 : 0.15) * KikoMovement.energy)
        let run = !tooTired && look != .low && stats.energy > 25 && Double.random(in: 0..<1) < runChance
        walk(to: tx, run: run) { [weak self] in
            guard let self = self else { return }
            self.strolling = false
            // Often she settles for a good sit (with living idle poses)
            // between legs — idle should be a big share of her day (~40%),
            // the rest being walks, runs, climbs and window adventures.
            if self.clock + 5 < self.nextReactAt && Double.random(in: 0..<1) < 0.45 {
                self.settle(for: 4...7)
            } else {
                self.idle()
            }
        }
        strolling = true
    }

    /// She stays put for a moment (a breather, tired, roaming switched off, or no room to walk).
    private func settle(for secs: ClosedRange<Double> = 3.5...6.5) {
        enter(.idle, for: .random(in: secs), pose: restPose(), say: nil, then: nil)
    }

    private var restKey = "", restChoice = "desk_sit"
    private var lastMomentPose = ""
    private var lastPlay = ""
    private var heldSince: Double = 0, lastDragAt: Double = -10    // being held: when, and last movement
    private var nextEarTwitchAt: Double = 0, earTwitchUntil: Double = 0   // sleeping: occasional ear twitch
    private var nextReactAt: Double = 0        // when the next little reaction is due
    private var reacting = false               // a scheduled reaction is playing out
    private var strolling = false              // the current walk is a free roam
    private var lastWindowAt: Double = 0       // last time she was up on a window

    /// How she sits when resting: legs dangling on a window, a hat at festivals, a leaf umbrella in the rain…
    private func restPose() -> String {
        // keep the same sitting pose while nothing changes, so she doesn't fidget
        let key = "\(ledge.window ?? 0)|\(String(describing: sky))|\(look)|\(tooTired)|\(String(describing: festival))"
        if key == restKey && Int.random(in: 0..<6) != 0 { return restChoice }
        restKey = key
        restChoice = pickRestPose()
        return restChoice
    }

    private func pickRestPose() -> String {
        if tooTired { return Bool.random() ? "mood_tired" : "life_curl" }
        if ledge.window != nil { return ["dangle_1", "dangle_2", "desk_ledge", "desk_sit"].randomElement()! }
        if sky == .rain || sky == .storm { return "fest_umbrella" }
        if sky == .snow { return Bool.random() ? "fest_snow" : "desk_sit" }
        switch festival {
        case .christmas?, .christmasSeason?: if Int.random(in: 0..<3) == 0 { return "fest_santa" }
        case .newYear?, .newYearsEve?: if Bool.random() { return "fest_party" }
        default: break
        }
        if look == .charged && Bool.random() { return "mood_charged" }
        if look == .low { return "mood_tired" }
        return "desk_sit"
    }

    private func finish() {
        let next = then
        then = nil
        if let next = next { next() } else { idle() }
    }

    private var walkSpeed: CGFloat {
        switch look {
        case .charged: return 95
        case .low: return 42
        case .normal: return 70
        }
    }

    private func walk(to x: CGFloat, run: Bool = false, then next: (() -> Void)?) {
        targetX = min(max(x, ledge.minX), ledge.maxX)
        running = run
        trotting = !run && !Sprites.trot.isEmpty && look != .low && abs(targetX - foot.x) > unit * 2.5
        speed = run ? 230 : (trotting ? walkSpeed * 1.7 : walkSpeed)
        // Start from rest; accelerate in tick. If already walking, keep the
        // current velocity so a new target turns her smoothly.
        if mode != .walk { walkSpeedCur = 0 }
        mode = .walk
        strolling = false
        view.bubble = nil
        then = next
    }

    /// Frame-rate independent exponential damp toward a target value.
    private func damp(_ current: CGFloat, _ target: CGFloat, dt: Double, rate: CGFloat) -> CGFloat {
        let f = CGFloat(1 - exp(-dt * Double(rate)))
        return current + (target - current) * min(1, max(0, f))
    }

    /// A breathing cycle for idle/sleep: a main wave plus a slower secondary
    /// wave so it never feels metronomic. Returns vertical lift, squash, and
    /// the breath wave itself (-1...1) for picking inhale/exhale poses.
    private func breathing(rate: Double, depth: CGFloat, liftAmp: CGFloat) -> (lift: CGFloat, squash: CGFloat, wave: CGFloat) {
        let r = rate * paceNow
        let s = CGFloat(sin(clock * r)) * 0.85 + CGFloat(sin(clock * r * 0.5 + 1.1)) * 0.15
        return (s * liftAmp, s * depth, s)
    }

    /// Anchor-based idle sequencer (20-frame sheet): builds the next due
    /// micro-fidget / breathing / behavioral sequence and returns the frame
    /// to show now, always returning to the neutral anchor (idle20_01)
    /// between reactions.
    private func idleSequenceSprite() -> String {
        if idleSeqQueue.isEmpty {
            let anchor = "idle20_01"
            func enqueue(_ steps: [(String, Double)]) {
                var t = clock
                idleSeqQueue = steps.map { frame, dur in
                    t += dur / paceNow
                    return (frame: frame, until: t)
                }
            }
            if clock >= nextBehavSeqAt {
                nextBehavSeqAt = clock + Double.random(in: 20...30) / paceNow
                switch Int.random(in: 0..<(stats.hunger > 55 ? 5 : 4)) {
                case 3: enqueue([("idle20_15", 1.3), (anchor, 0.35)])                    // happy tail-up, eyes closed
                case 4: enqueue([("idle20_13", 1.1), (anchor, 0.35)])                    // a grumpy little paw lift
                case 0: enqueue([("idle20_06", 0.2), ("idle20_19", 0.8), ("idle20_16", 0.4), (anchor, 0.3)])
                case 1: enqueue([("idle20_11", 0.2), ("idle20_18", 1.2), ("idle20_20", 0.5), (anchor, 0.3)])
                default: enqueue([("idle20_10", 0.3), ("idle20_14", 2.5), ("idle20_20", 0.8), (anchor, 0.3)])
                }
            } else if clock >= nextBreathSeqAt {
                nextBreathSeqAt = clock + Double.random(in: 8...15) / paceNow
                if Bool.random() {
                    enqueue([("idle20_05", 0.4), ("idle20_16", 1.2), (anchor, 0.3)])
                } else {
                    enqueue([("idle20_05", 0.3), ("idle20_06", 1.5), ("idle20_07", 0.35), (anchor, 0.3)])
                }
            } else if clock >= nextMicroSeqAt {
                nextMicroSeqAt = clock + Double.random(in: 2...4) / paceNow
                switch Int.random(in: 0..<5) {
                case 4: enqueue([("idle20_03", 0.3), (anchor, 0.3)])                     // ear twitch
                case 0: enqueue([("idle20_02", 0.15), (anchor, 0.3), ("idle20_04", 0.4), (anchor, 0.3)])
                case 1: enqueue([("idle20_08", 0.18), (anchor, 0.15), ("idle20_09", 0.18), (anchor, 0.3)])
                case 2: enqueue([("idle20_11", 0.25), ("idle20_12", 0.3), (anchor, 0.3)])
                default: enqueue([("idle20_17", 0.45), (anchor, 0.25)])
                }
            }
        }
        if let first = idleSeqQueue.first {
            if clock >= first.until {
                idleSeqQueue.removeFirst()
                return idleSeqQueue.first?.frame ?? "idle20_01"
            }
            return first.frame
        }
        return "idle20_01"
    }

    /// Steer `foot.x` toward a moving target with limited acceleration.
    /// Her speed builds up, eases off near the target and reverses smoothly,
    /// instead of snapping to full speed for one frame and stopping dead.
    @discardableResult
    private func pursue(_ targetX: CGFloat, maxSpeed: CGFloat, accel: CGFloat, dt: Double) -> CGFloat {
        let dx = targetX - foot.x
        let desired = min(maxSpeed, max(-maxSpeed, dx * 7))
        let dv = desired - chaseVelocity
        let limit = accel * CGFloat(dt)
        chaseVelocity += min(limit, max(-limit, dv))
        foot.x += chaseVelocity * CGFloat(dt)
        return chaseVelocity
    }

    private func hop(to p: CGPoint, landing: Ledge, then next: (() -> Void)?) {
        hopFrom = foot
        hopTo = p
        hopLedge = landing
        hopT = 0
        hopTookOff = false
        hopDur = 0.75 + Double(min(1.0, hypot(p.x - foot.x, p.y - foot.y) / 900))
        facingLeft = p.x < foot.x
        mode = .hop
        view.bubble = nil
        // Make sure she's in front for the whole arc, even over the target window.
        window.orderFrontRegardless()
        then = next
    }

    private func fall(say: String? = nil) {
        mode = .fall
        vy = 0
        then = nil
        view.bubble = say
    }

    /// Get onto another ledge: walk along this one as far as needed, then hop across.
    private func travel(to target: Ledge, then next: (() -> Void)?) {
        if target.window == ledge.window { next?(); return }
        let landX = min(max(foot.x + CGFloat.random(in: -unit * 2...unit * 2), target.minX), target.maxX)
        let nearX = min(max(landX - (landX > foot.x ? unit * 1.6 : -unit * 1.6), ledge.minX), ledge.maxX)
        let go = { [weak self] in
            guard let self = self else { return }
            self.hop(to: CGPoint(x: landX, y: target.y), landing: target, then: next)
        }
        if abs(nearX - foot.x) > unit * 0.3 { walk(to: nearX, then: go) } else { go() }
    }

    private func toGround(then next: @escaping () -> Void) {
        if ledge.window == nil { next() } else { travel(to: ground, then: next) }
    }

    // MARK: the bamboo

    private func climbX(_ name: String) -> CGFloat {
        let s = Sprites.get(name)
        let frac = s.stalk ?? 0.6
        return bamboo.stalkX - (frac - 0.5) * s.units.width * unit
    }

    /// `fast`: asked from the menu, so she runs to the bamboo.
    func climbBamboo(fast: Bool = false) {
        if fast && refuseIfTired() { return }
        wake()
        bambooTrip = true
        toGround { [weak self] in
            guard let self = self else { return }
            self.walk(to: self.ground.maxX, run: fast) { [weak self] in
                guard let self = self else { return }
                self.facingLeft = false
                self.stats.bump(\.climbs)
                self.mode = .climb
                self.climbPhase = 0
                self.view.bubble = nil
            }
        }
    }

    // MARK: food

    /// Drops a snack near Kiko; she spots it, walks over, picks it up and eats it.
    func serve(_ kind: Food.Kind) {
        if mode == .hidden { return }
        wake()
        let g = ground
        let side: CGFloat = foot.x < (g.minX + g.maxX) / 2 ? 1 : -1
        let x = min(max(foot.x + side * unit * CGFloat.random(in: 1.6...2.6), g.minX + unit * 0.3), g.maxX - unit * 0.3)
        food.drop(kind, at: CGPoint(x: x, y: g.y), unit: unit)
        act("turn_front", say: kind == .apple ? "ooh, an apple!" : "ooh, bamboo!", for: 1.1) { [weak self] in
            self?.goEat(kind)
        }
    }

    private func goEat(_ kind: Food.Kind) {
        toGround { [weak self] in
            guard let self = self else { return }
            let fx = self.food.position.x
            let fromLeft = fx > self.foot.x
            if kind == .apple {
                // the pickup frames face right with the apple at their front edge
                let w = Sprites.get("pickup_1").units.width * self.unit
                let stand = fx + (fromLeft ? -w * 0.42 : w * 0.42)
                self.walk(to: stand, run: abs(stand - self.foot.x) > self.unit * 3) {
                    self.facingLeft = !fromLeft
                    self.food.pickUp()                                 // the frames draw the apple from here on
                    self.act("pickup_1", say: "sniff sniff", for: 0.9) {
                        self.act("pickup_2", say: nil, for: 0.6) {
                            self.act("pickup_3", say: "got it!", for: 0.7) { self.eat(kind) }
                        }
                    }
                }
            } else {
                let stand = fx + (fromLeft ? -self.unit * 0.42 : self.unit * 0.42)
                self.walk(to: stand, run: abs(stand - self.foot.x) > self.unit * 3) {
                    self.facingLeft = !fromLeft
                    self.act("hop_1", say: nil, for: 0.55) {          // bends down and picks it up
                        self.food.pickUp()
                        self.eat(kind)
                    }
                }
            }
        }
    }

    private func eat(_ kind: Food.Kind) {
        stats.bump(\.snacks)
        if kind == .apple {
            stats.hunger -= 25; stats.joy += 10; stats.energy += 25; stats.clamp()
            actAnim(["apple_1", "apple_2"], rate: 1.25, say: "crunch crunch 🍎", for: 3.6) { [weak self] in
                self?.act("turn_front", say: "thank you ♥", for: 1.8) { self?.idle() }
            }
        } else {
            stats.hunger -= 55; stats.joy += 6; stats.energy += 45; stats.bamboo += 1; stats.clamp()
            act("life_eat", say: "munch munch 🎋", for: 4) { [weak self] in
                guard let self = self else { return }
                self.bamboo.layout(area: self.area, unit: self.unit, growth: self.stats.bamboo)
                self.bambooShowUntil = self.clock + 4
                self.act("turn_front", say: "my bamboo grew! 🎋", for: 2.4) { self.idle() }
            }
        }
    }

    func feed() { serve(.bamboo) }

    /// Kiko is out of energy: she asks for food instead of doing what you asked.
    private func askForFood() {
        let lines = ["feed me… 🎋", "i'm too tired… feed me 🎋", "no energy… bamboo please? 🎋", "feed me first 🥺🎋"]
        act(Bool.random() ? "mood_hungry" : "mood_tired", say: lines.randomElement()!, for: 2.8) { [weak self] in self?.idle() }
    }

    /// True (and she asks for food) if she's too tired for what the user asked.
    private func refuseIfTired() -> Bool {
        guard tooTired else { return false }
        if mode == .hidden { show() }
        if mode == .sleep || mode == .branch { sleptForIdle = false }
        askForFood()
        return true
    }
    func apple() { serve(.apple) }

    // MARK: public actions (menu, alerts)

    /// Dozes off (drowsy frames), curls up, sleeps, then wakes with a yawn and a stretch.
    func nap() {
        if callBlocked || fallingAsleep || mode == .sleep { return }
        wake()
        sleptForIdle = false
        fallingAsleep = true
        if Sprites.has("sw_1") {
            actAnim(["sw_1", "sw_2"], rate: 0.9, once: true, say: nil, for: 2.4) { [weak self] in self?.curlUp() }
        } else {
            act("sleepy", say: nil, for: 2.4) { [weak self] in self?.curlUp() }
        }
    }

    private func curlUp() {
        fallingAsleep = false
        stats.bump(\.naps)
        triggerSquash(-0.05)
        let newArt = Sprites.has("sw_3")
        nextEarTwitchAt = clock + .random(in: 5...9)
        nextSnoreAt = clock + .random(in: 3...6)
        enter(.sleep, for: 25, pose: newArt ? "sw_3" : "life_curl", say: KikoMovement.chatter("z z z"), then: { [weak self] in
            guard let self = self else { return }
            if newArt {
                // Lifts her head, sits up rubbing an eye, then a big stretch.
                self.actAnim(["sw_5", "sw_6"], rate: 1.1, once: true, say: nil, for: 2.0) {
                    self.act("desk_stretch", say: KikoMovement.chatter("*big stretch*"), for: 2) { self.idle() }
                }
            } else {
                self.act("habit_yawn", say: nil, for: 1.9) {
                    self.act("desk_stretch", say: KikoMovement.chatter("*big stretch*"), for: 2) { self.idle() }
                }
            }
        })
    }

    /// After the welcome guide: Kiko pops up on top of her Home window, says hi, then hops down to the ground.
    func entrance(from home: NSWindow) {
        guard !quiet, !meetingHidden else { idle(); return }
        wake()
        hiddenUntil = nil
        let r = home.frame
        if let pic = KikoPresence.shared.pictureOnScreen(in: home) {
            // Right where her picture was: she steps out of it (the picture shows her empty bamboo spot).
            let y = pic.minY + pic.height * 0.1
            ledge = Ledge(window: nil, minX: pic.midX, maxX: pic.midX, y: y, leftX: 0)
            foot = CGPoint(x: pic.midX, y: y)
        } else {
            ledge = Ledge(window: CGWindowID(home.windowNumber), minX: r.minX + unit * 0.6, maxX: r.maxX - unit * 0.6, y: r.maxY, leftX: r.minX)
            foot = CGPoint(x: r.midX - unit * 0.8, y: r.maxY)
        }
        facingLeft = false
        place()
        window.alphaValue = 1
        window.orderFrontRegardless()
        syncNotch()
        burst(.sparkle, 12)
        triggerSquash(0.09)
        noise(.chirp)
        KikoPresence.shared.outOfHome = true      // she has stepped out of her Home picture
        // If you grab her mid-way, the picture still comes back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { KikoPresence.shared.outOfHome = false }
        act("desk_wave", say: "hi! this is my home 🏡", for: 2.8) { [weak self] in
            guard let self = self else { return }
            self.act("turn_front", say: "see you down there!", for: 1.3) {
                let x = min(max(self.foot.x + self.unit * 1.2, self.ground.minX), self.ground.maxX)
                self.hop(to: CGPoint(x: x, y: self.ground.y), landing: self.ground) {
                    self.triggerSquash(-0.06)
                    KikoPresence.shared.outOfHome = false   // landed: her picture comes back
                    self.act("desk_wave", say: "wheee! 🎋", for: 1.6) { self.idle() }
                }
            }
        }
    }

    func wave() {
        if callBlocked || refuseIfTired() { return }
        wake()
        act("desk_wave", say: "hello!", for: 2.5) { [weak self] in self?.idle() }
    }

    func comeHere() {
        if callBlocked || refuseIfTired() { return }
        wake()
        toGround { [weak self] in
            guard let self = self else { return }
            self.walk(to: NSEvent.mouseLocation.x, run: true) { self.act("turn_front", say: "here!", for: 2) { self.idle() } }
        }
    }

    /// Runs straight home: the middle of the bottom of the screen, where she first appears.
    func comeHome() {
        if callBlocked { return }
        if mode == .hidden { show() }
        wake()
        toGround { [weak self] in
            guard let self = self else { return }
            self.walk(to: self.area.midX, run: true) {
                self.facingLeft = false
                self.act("desk_wave", say: KikoMovement.chatter("home! 🏡"), for: 1.6) { self.idle() }
            }
        }
    }

    func fact() {
        if callBlocked { return }
        wake()
        act("turn_front", say: Facts.all.randomElement(), for: 7) { [weak self] in self?.idle() }
    }

    /// Runs over to the cursor with a message. Used for agent events and reminders.
    /// `onShow` runs the moment the message actually appears (so speech matches the caption).
    private func deliver(_ message: String, urgent: Bool, seconds: Double, onShow: (() -> Void)? = nil) {
        // In fullscreen the pet is hidden; the notch carries the message instead.
        if quiet && notchLounge {
            notch.show(on: screen)
            notch.post(message, seconds: seconds, urgent: urgent)
            onShow?()
            return
        }
        if mode == .hidden { show() }
        if quiet { quietOverrideUntil = clock + seconds + 6; unquiet() }
        wake()
        toGround { [weak self] in
            guard let self = self else { return }
            self.walk(to: NSEvent.mouseLocation.x, run: true) {
                self.act(urgent ? "life_startled" : "desk_wave", say: message, for: seconds) { self.idle() }
                onShow?()
            }
        }
    }

    /// Agent events: kind is "done" or "needs".
    func alert(kind: String, message: String) {
        deliver(message, urgent: kind == "needs", seconds: kind == "needs" ? 14 : 9)
    }

    // MARK: updates (agents and other apps)

    /// A new update: shorten it, keep it in the news, and queue it for telling.
    func incoming(_ item: NewsItem) {
        Summarizer.short(item.text, from: item.source) { [weak self] short in
            var it = item
            it.short = short
            KikoNews.shared.add(it)
            self?.newsQueue.append(it)
            self?.flushNews()
        }
    }

    /// Tells the next update, or sums them up when three or more piled up.
    private func flushNews() {
        guard !newsQueue.isEmpty, clock >= newsBusyUntil else { return }
        let anyInput = CGEventType(rawValue: ~0)!
        let present = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput) < 60
        if newsQueue.count >= 3 {
            let batch = newsQueue
            newsQueue = []
            newsBusyUntil = clock + 14
            Summarizer.recap(batch) { [weak self] text in
                self?.tell(text, urgent: batch.contains { $0.needsYou }, seconds: 13, spoken: KikoUpdates.readAloud)
                if present { KikoNews.shared.markRead() }
            }
            return
        }
        let it = newsQueue.removeFirst()
        let secs: Double = it.needsYou ? 14 : 10
        newsBusyUntil = clock + secs + 1
        tell(it.line, urgent: it.needsYou, seconds: secs, spoken: KikoUpdates.readAloud)
        if present { KikoNews.shared.markRead() }
    }

    /// Start-up / wake brief: hello for the time of day, weather, next event, and what's waiting.
    func brief(waking: Bool) {
        // Not while the welcome guide is still open on a first launch.
        guard KikoUpdates.startupBrief, !WelcomeWindow.shouldShowOnLaunch else { return }
        let h = Calendar.current.component(.hour, from: Date())
        var parts = [h < 12 ? "good morning!" : (h < 18 ? "good afternoon!" : "good evening!")]
        if waking { parts[0] = "welcome back!" }
        if let t = weather.tempC {
            parts.append("\(Int(t.rounded()))°\(weather.city.map { " in \($0)" } ?? "")")
        }
        if KikoNotch.calendar, KikoCalendar.authorized { calendar.refresh() }
        if KikoNotch.calendar, KikoCalendar.authorized, let e = calendar.next {
            let f = DateFormatter(); f.timeStyle = .short; f.dateStyle = .none
            parts.append("next: \(e.title) at \(f.string(from: e.start))")
        }
        let waiting = KikoNews.shared.unread.count + newsQueue.count
        if waiting > 0 { parts.append("\(waiting) update\(waiting == 1 ? "" : "s") for you") }
        tell(parts.joined(separator: " · "), urgent: false, seconds: 9, spoken: KikoUpdates.readAloud)
        newsBusyUntil = clock + 9.5
        // Then the updates themselves, summed up.
        if waiting > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                guard let self = self else { return }
                self.newsQueue.removeAll()
                self.recapNow(spoken: KikoUpdates.readAloud)
            }
        }
    }

    /// ⌥⌘R: Kiko sums up what you missed (or the last few updates), out loud.
    func recapNow(spoken: Bool = true) {
        let news = KikoNews.shared
        let items = news.unread
        guard !items.isEmpty else {
            tell(["no new notifications 🎋", "nothing new, all quiet! 🎋", "no news yet ✨"].randomElement()!,
                 urgent: false, seconds: 3.5, spoken: spoken)
            return
        }
        Summarizer.recap(items) { [weak self] text in
            self?.tell(text, urgent: false, seconds: 12, spoken: spoken)
            news.markRead()
        }
    }

    private func tell(_ text: String, urgent: Bool, seconds: Double, spoken: Bool) {
        // Speak (or squeak) when the caption appears, not while she's still running over.
        deliver(Summarizer.clip(text, 150), urgent: urgent, seconds: seconds) {
            if spoken { KikoVoice.shared.say(text) } else { SoundBoard.shared.play(urgent ? .startled : .alert) }
        }
    }

    /// A quick line from Kiko where she is (desktop or notch), without walking over.
    func say(_ line: String) {
        if quiet && notchLounge { notch.post(line, seconds: 2.5); return }
        view.bubble = line
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in if self?.view.bubble == line { self?.view.bubble = nil } }
    }

    /// Settings → "Show me" buttons.
    func testAgentUpdate() {
        incoming(NewsItem(source: "Claude Code", detail: "kiko", text: "Added one-click agent connections and taught Kiko to read notifications.",
                          short: "", needsYou: false, fromAgent: true))
    }
    func testAppUpdate() {
        incoming(NewsItem(source: "Messages", detail: "Sam", text: "are we still on for dinner at 7?", short: "", needsYou: false, fromAgent: false))
    }

    /// Her own noises, kept quiet while she's tucked away (full screen, hidden).
    private func noise(_ s: KikoSound, volume: Float = 1) {
        guard !quiet, !meetingHidden, mode != .hidden else { return }
        SoundBoard.shared.play(s, volume: volume)
    }

    /// Kiko waves goodbye and fades away. `minutes` = come back by herself after that long.
    func hide(for minutes: Double? = nil) {
        guard mode != .hidden else { return }
        wake()
        hiddenUntil = minutes.map { Date().addingTimeInterval($0 * 60) }
        act("habit_bye", say: "see you later! 🎋", for: 1.5) { [weak self] in
            guard let self = self else { return }
            self.fade(to: 0)
            self.actAnim(["habit_walk1", "habit_walk2"], rate: 2.2, say: nil, for: 1.0) { self.finishHiding() }
        }
    }

    private func finishHiding() {
        mode = .hidden
        window.alphaValue = 0
        view.bubble = nil
        bamboo.setVisible(false)
        food.pickUp()
        syncNotch()            // always-on notch: mini Kiko moves into the island
    }

    func show() {
        guard mode == .hidden else { return }
        hiddenUntil = nil
        ledge = ground
        foot = CGPoint(x: min(max(NSEvent.mouseLocation.x, ground.minX), ground.maxX), y: ground.y)
        place()
        if quiet || meetingHidden { window.alphaValue = 0 } else { window.alphaValue = 1; window.orderFrontRegardless() }
        act("desk_wave", say: "i'm back! 🎋", for: 2) { [weak self] in self?.idle() }
        syncNotch()            // always-on notch: back to sitting flush with the notch
    }

    private func fade(to a: CGFloat, over secs: Double = 0.5) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = secs
            window.animator().alphaValue = a
        }
    }

    private func wake() {
        fallingAsleep = false
        // Interrupted mid-air or up the bamboo, she has to be put back on the ground. Fade her
        // in there instead of popping, so it reads as "she hopped down" rather than a teleport.
        // (Stepped per frame in tick, not with an alpha animation, which the window server can drop.)
        let snaps: Set<Mode> = [.climb, .branch, .slide, .hop, .fall, .hiding]
        if snaps.contains(mode), !quiet, !meetingHidden {
            snapFadeStart = clock
            window.alphaValue = 0.15
        }
        bambooTrip = false
        if leafGame.running { leafGame.stop() }
        if tugGame.running { tugGame.stop() }
        if laserGame.running { laserGame.stop() }
        if butterflyGame.running { butterflyGame.stop() }
        if mode == .laser || mode == .butterfly { mode = .idle; then = nil }
        if dancing { dancing = false; manualDance = false }
        if mode == .sleep || mode == .branch { sleptForIdle = false }
        if mode == .climb || mode == .branch || mode == .slide { foot.y = ground.y; ledge = ground; foot.x = min(foot.x, ground.maxX) }
        if mode == .hop, let l = hopLedge { foot = CGPoint(x: min(max(hopTo.x, l.minX), l.maxX), y: l.y); ledge = l }
        if mode == .fall || mode == .peekOver || mode == .hang { foot.y = ledge.y }
        if mode == .hiding { ledge = ground; foot = CGPoint(x: min(max(foot.x, ground.minX), ground.maxX), y: ground.y) }
    }

    // MARK: games

    func startLeafGame() {
        if callBlocked || refuseIfTired() { return }
        if mode == .hidden { show() }
        wake()
        toGround { [weak self] in
            guard let self = self else { return }
            self.act("turn_front", say: "touch the leaves before i eat them! 🍃", for: 2.2) {
                self.leafGame.start(area: self.area, unit: self.unit)
                self.stats.bump(\.games)
                self.mode = .game
                self.view.bubble = self.leafGame.scoreText
            }
        }
    }

    private func leafGameOver(you: Int, kiko: Int) {
        let score = "you \(you) · kiko \(kiko)"
        if kiko > you { stats.bump(\.gameWins) }
        if you > kiko {
            act("desk_wave", say: "you win! 🏆 \(score)", for: 3.5) { [weak self] in self?.idle() }
        } else if kiko > you {
            act("laugh", say: "i win! 😋 \(score)", for: 3.5) { [weak self] in self?.idle() }
        } else {
            act("turn_front", say: "a tie! 🤝 \(score)", for: 3.5) { [weak self] in self?.idle() }
        }
        stats.joy += 15; stats.clamp()
    }

    /// Tug of war: she grips a bamboo stick; you drag its handle to pull her across.
    func startTug() {
        if callBlocked || refuseIfTired() { return }
        if mode == .hidden { show() }
        wake()
        toGround { [weak self] in
            guard let self = self else { return }
            let x = min(max(self.foot.x, self.ground.minX + self.unit * 4.5), self.ground.maxX - self.unit * 3.4)   // room both ways
            self.walk(to: x) {
                self.facingLeft = false
                self.act("tug_1", say: "tug of war! pull the stick! 💪", for: 1.6) {
                    self.tugStartX = self.foot.x
                    self.tugStartTime = self.clock
                    self.tugGrabbed = false
                    let m = self.mouth("tug_1")
                    self.tugGame.start(area: self.area, unit: self.unit, handle: CGPoint(x: m.x - self.unit * 1.3, y: m.y))
                    self.stats.bump(\.games)
                    self.mode = .tug
                    self.pose = "tug_1"
                    self.view.bubble = nil
                }
            }
        }
    }

    /// Where the stick leaves Kiko's mouth (screen coordinates) for a tug frame.
    private func mouth(_ name: String) -> CGPoint {
        let s = Sprites.get(name)
        let w = s.units.width * unit, h = s.units.height * unit
        let y0 = foot.y - s.base * h
        return CGPoint(x: foot.x - w / 2 + 2, y: y0 + (s.stickY ?? 0.5) * h)
    }

    private func tugOver(userWon: Bool) {
        tugGame.stop()
        if !userWon { stats.bump(\.gameWins) }
        stats.joy += 12; stats.clamp()
        if userWon {
            act("tug_3", say: "you win! 💪 you're strong!", for: 2.6) { [weak self] in
                self?.act("desk_wave", say: "rematch? 😤", for: 1.6) { self?.idle() }
            }
        } else {
            act("mood_charged", say: "i win! 😤 red pandas are strong!", for: 2.8) { [weak self] in self?.idle() }
        }
    }

    /// Kiko hides somewhere with only the very tip of her tail poking out. Click the tail to find her.
    func startHideAndSeek() {
        if callBlocked || refuseIfTired() { return }
        if mode == .hidden { show() }
        wake()
        stats.bump(\.games)
        act("turn_front", say: "hide and seek! count to 10 🙈", for: 2.4) { [weak self] in
            guard let self = self else { return }
            self.fade(to: 0)
            self.mode = .act
            self.until = self.clock + 0.6
            self.then = { [weak self] in self?.hideSomewhere() }
        }
    }

    private func hideSomewhere() {
        let a = area
        let tail = Sprites.get("prop_tail")
        let tw = tail.units.width * unit, th = tail.units.height * unit
        let peekOut = tw * 0.17                       // just the tip shows
        // behind a window's side edge if there's a good one, otherwise behind the edge of the screen
        let spots = appWindows().filter { $0.rect.height > th * 1.6 && $0.rect.width > tw }.prefix(4)
        var edgeX: CGFloat, flip: Bool, y: CGFloat
        if let w = spots.randomElement(), Bool.random() || spots.count > 1 {
            flip = Bool.random()
            edgeX = flip ? w.rect.minX : w.rect.maxX
            if edgeX - peekOut < a.minX || edgeX + peekOut > a.maxX { flip.toggle(); edgeX = flip ? w.rect.minX : w.rect.maxX }
            let lo = max(a.minY, w.rect.minY + th * 0.2)
            y = CGFloat.random(in: lo...max(lo + 1, min(a.maxY - th, w.rect.maxY - th * 1.2)))
        } else {
            flip = Bool.random()
            edgeX = flip ? a.maxX : a.minX
            let lo = a.minY + unit
            y = CGFloat.random(in: lo...max(lo + 1, a.maxY - th - unit))
        }
        hideFlip = flip
        hideEdgeX = edgeX
        // tail tip points right in the picture; flipped it points left
        foot.x = flip ? edgeX - peekOut + tw / 2 : edgeX + peekOut - tw / 2
        foot.y = y
        place()
        mode = .hiding
        pose = "prop_tail"
        view.bubble = nil
        hideStarted = clock
        nextWiggle = clock + .random(in: 12...18)
        fade(to: 1)
    }

    private func foundKiko(byUser: Bool) {
        view.clipRect = nil
        stats.joy += byUser ? 15 : 5; stats.clamp()
        if !byUser { stats.bump(\.gameWins) }
        let secs = Int(clock - hideStarted)
        let line = byUser ? "you found me! 🎉 (\(secs)s)" : "here i am! 😜 you didn't find me"
        act("life_startled", say: line, for: 2.2) { [weak self] in
            guard let self = self else { return }
            self.ledge = self.ground
            self.fall()
        }
    }

    // MARK: music & meetings

    /// True when she should be still: a call or a fullscreen app owns the screen.
    private var callBlocked: Bool { meeting || quiet || meetingHidden }

    private var canDance: Bool {
        guard musicDances, !meeting, !quiet, !meetingHidden, mode != .hidden, !tooTired,
              !leafGame.running, !tugGame.running, !laserGame.running, !butterflyGame.running,
              Date() > danceSnoozeUntil else { return false }
        switch mode {
        case .held, .hop, .fall, .climb, .branch, .slide, .hiding, .game, .tug, .ball, .peekOver, .hang, .typing:
            return false
        default:
            return true
        }
    }

    private func startDance(manual: Bool = false) {
        guard !dancing else { return }
        if mode == .walk { strolling = false; then = nil }
        wake()
        dancing = true
        manualDance = manual
        danceStartedAt = clock
        dancePatternBar = -1
        stats.bump(\.dances)
        mode = .dance
        pose = "desk_sit_sway"
        view.bubble = ["music! 🎶", "ooh, i love this one 🎵", "dance with me! 💃", "bop bop bop 🎶"].randomElement()!
        until = clock + 3.2
        nextReactAt = clock + 20
        triggerSquash(0.05)
    }

    /// A dance on demand, whether or not music is playing. Notch Kiko dances along.
    func dance() {
        notch.setDancing(true)
        if mode == .hidden { show() }
        if callBlocked || refuseIfTired() { return }
        if mode == .dance { return }
        startDance(manual: true)
    }

    var isDancing: Bool { mode == .dance }

    /// Which menu bar glyph fits what she's doing right now.
    var menuBarMood: String {
        switch mode {
        case .sleep: return "sleep"
        case .dance: return "dance"
        case .typing: return "work"
        default: return "kiko"
        }
    }

    /// Stops a dance (desktop and notch).
    func stopDance() {
        notch.setDancing(false)
        if mode == .dance { endDance(say: KikoMovement.chatter("phew! 🎶")) }
    }

    private func endDance(say line: String?, snooze: Bool = false) {
        guard dancing else { return }
        dancing = false
        manualDance = false
        if snooze { danceSnoozeUntil = Date().addingTimeInterval(90) }
        guard mode == .dance else { return }
        if let line = line {
            act("desk_wave", say: line, for: 2.2) { [weak self] in self?.idle() }
        } else {
            idle()
        }
    }

    /// Once a second: is music playing, and is the mic or camera in use?
    /// Processes that were already doing this at launch are ignored until they stop,
    /// so always-on audio devices and virtual meeting apps don't pin her down.
    /// A real song (from Now Playing), not system sounds, notification dings, her own noises or the
    /// speech voice. Short pause blips (browsers between tracks) are smoothed over. Without the
    /// Now Playing helper, falls back to "some app is playing audio", minus known system noise makers.
    private func songIsPlaying(_ now: Date) -> Bool {
        if nowPlaying.available {
            let t = nowPlaying.track
            if t.hasSong && t.playing && t.bundleID != Bundle.main.bundleIdentifier { songLastPlayingAt = now }
            return now.timeIntervalSince(songLastPlayingAt) < 2.5
        }
        let noise: Set<String> = ["SystemSoundServer", "coreaudiod", "NotificationCenter", "UserNotificationCenter",
                                  "speechsynthesisd", "com.apple.speech.speechsynthesisd", "AXVisualSupportAgent", "Kiko"]
        var users = MediaUse.outputUsers()
        users = users.filter { pid in
            guard let name = MediaUse.path(of: pid).map({ ($0 as NSString).lastPathComponent }) else { return true }
            return !noise.contains(name) && !name.lowercased().contains("speech")
        }
        ignoredOutput.formIntersection(users)
        return !users.subtracting(ignoredOutput).isEmpty
    }

    private func checkMedia() {
        let now = Date()

        var playing = false
        if musicDances {
            playing = songIsPlaying(now)
            if playing {
                silentSince = nil
                if musicSince == nil {
                    musicSince = now
                    wokeForMusic = false
                    nextMusicDanceAt = now.addingTimeInterval(2)
                    danceStintEnds = nil
                }
                if dancing && !manualDance, let end = danceStintEnds, now >= end {
                    // Take a break and just live for a bit; she'll dance again later in the song.
                    danceStintEnds = nil
                    nextMusicDanceAt = now.addingTimeInterval(.random(in: 25...50))
                    endDance(say: KikoMovement.chatter(["phew, little break 🎶", "*humming along*", "still a bop 🎵"].randomElement()!))
                } else if !dancing, let next = nextMusicDanceAt, now >= next, canDance,
                          !(mode == .sleep && wokeForMusic) {
                    startDance()
                    wokeForMusic = true
                    danceStintEnds = now.addingTimeInterval(.random(in: 25...45))
                    nextMusicDanceAt = nil
                } else if !dancing, nextMusicDanceAt == nil {
                    nextMusicDanceAt = now.addingTimeInterval(.random(in: 25...50))
                }
            } else {
                musicSince = nil
                wokeForMusic = false
                danceStintEnds = nil
                nextMusicDanceAt = nil
                if dancing && !manualDance {
                    if silentSince == nil { silentSince = now }
                    if let since = silentSince, now.timeIntervalSince(since) >= 3 {
                        endDance(say: "that was fun! 🎶")
                    }
                } else if !dancing {
                    silentSince = nil
                }
            }
        } else if dancing && !manualDance {
            endDance(say: nil)
        }

        // Mini Kiko in the notch follows the same music and call state.
        // When calls are set to "ignore", the notch stays playful.
        notch.setAmbient(music: playing, meeting: meeting, behavior: callBehavior)
    }

    /// A snack nibbled in the notch. Counts and feeds her like a real one,
    /// without sending the pet walking over to it.
    private func notchSnack() {
        guard notch.isVisible else { return }
        stats.bump(\.snacks)
        stats.hunger -= 20
        stats.joy += 8
        stats.energy += 20
        stats.clamp()
    }

    /// Feeding from the clicked notch card: same effects as a real snack,
    /// applied immediately (the desktop pet may be hidden in fullscreen).
    private func feedNotch(_ kind: Food.Kind) {
        guard notch.isVisible else { return }
        stats.bump(\.snacks)
        switch kind {
        case .apple:
            stats.hunger -= 25; stats.joy += 10; stats.energy += 25
        case .bamboo:
            stats.hunger -= 55; stats.joy += 6; stats.energy += 45; stats.bamboo += 1
            bamboo.layout(area: area, unit: unit, growth: stats.bamboo)
        }
        stats.clamp()
        stats.save()
    }

    private func enterMeeting() {
        guard !meeting else { return }
        meeting = true
        stats.bump(\.meetings)
        if dancing { endDance(say: nil) }

        if callBehavior == .hide {
            meetingHidden = true
            applyVisibility(animated: false)
            return
        }
        if meetingHidden { meetingHidden = false; applyVisibility() }
        if mode == .hidden { return }
        if mode == .sleep || mode == .branch { return }       // let her sleep through it

        if leafGame.running { leafGame.stop() }
        if tugGame.running { tugGame.stop() }
        if laserGame.running { laserGame.stop() }
        if butterflyGame.running { butterflyGame.stop() }
        bambooTrip = false
        strolling = false
        then = nil
        view.bubble = nil

        // Let jumps, falls and being carried finish; everything else settles now.
        if mode == .hop || mode == .fall || mode == .held || mode == .ball || mode == .hiding { return }
        if mode == .climb || mode == .slide {
            ledge = ground
            foot.y = ground.y
            foot.x = min(foot.x, ground.maxX)
        }
        if mode == .peekOver || mode == .hang { foot.y = ledge.y }
        enter(.idle, for: 3.5, pose: restPose(), say: "🤫 i'll be quiet", then: nil)
    }

    private func meetingIdle() {
        guard meeting, callBehavior == .quiet else { return }
        enter(.idle, for: 3600, pose: restPose(), say: nil, then: nil)
    }

    private func endMeeting() {
        guard meeting else { return }
        meeting = false
        callSince = nil
        callEndSince = nil
        testMeeting = false
        if meetingHidden {
            meetingHidden = false
            applyVisibility()
        }
        musicSince = Date()
        danceSnoozeUntil = Date().addingTimeInterval(5)
        guard !quiet, mode != .hidden, !dancing else { return }
        if mode == .sleep || mode == .branch { return }
        if mode == .hop || mode == .fall || mode == .held || mode == .ball || mode == .hiding { return }
        wake()
        act("desk_wave", say: "all done! 🎉", for: 2.2) { [weak self] in self?.idle() }
        nextReactAt = clock + .random(in: 8...12)
    }

    private func callBehaviorChanged() {
        if callBehavior == .off {
            if meeting { testMeeting = false; endMeeting() }
            return
        }
        guard meeting else { return }
        switch callBehavior {
        case .hide:
            meetingHidden = true
            applyVisibility(animated: false)
        case .quiet:
            if meetingHidden { meetingHidden = false; applyVisibility() }
            if mode != .hidden && mode != .sleep && mode != .branch { meetingIdle() }
        case .off:
            break
        }
    }

    // MARK: laser pointer

    func toggleLaser() {
        if laserGame.running { stopLaser(say: "aww, the laser went away 🥺") }
        else { startLaser() }
    }

    private func startLaser() {
        if callBlocked || refuseIfTired() { return }
        if mode == .hidden { show() }
        wake()
        toGround { [weak self] in
            guard let self = self else { return }
            if self.callBlocked { return }
            self.wake()
            self.laserGame.start(area: self.area, unit: self.unit, near: self.foot)
            self.stats.bump(\.games)
            self.mode = .laser
            self.pose = "turn_front"
            self.view.bubble = "ooh, a laser! 🔴"
            self.laserBubbleUntil = self.clock + 2.6
            self.nextReactAt = self.clock + 50
        }
    }

    private func stopLaser(say line: String?) {
        guard laserGame.running else { return }
        laserGame.stop()
        if mode == .laser { mode = .idle; then = nil }
        if let line = line {
            act("habit_look", say: line, for: 2.4) { [weak self] in self?.idle() }
        } else {
            idle()
        }
    }

    // MARK: butterfly toy

    func toggleButterfly() {
        if butterflyGame.running { stopButterfly(say: "the butterfly fluttered away 🦋") }
        else { startButterfly() }
    }

    private func startButterfly() {
        if callBlocked || refuseIfTired() { return }
        if mode == .hidden { show() }
        wake()
        toGround { [weak self] in
            guard let self = self else { return }
            if self.callBlocked { return }
            self.wake()
            if self.laserGame.running { self.laserGame.stop() }
            self.butterflyGame.start(area: self.area, unit: self.unit, near: self.foot)
            self.stats.bump(\.games)
            self.mode = .butterfly
            self.pose = "turn_front"
            self.view.bubble = "ooh, a butterfly! 🦋"
            self.butterflyBubbleUntil = self.clock + 2.6
            self.nextReactAt = self.clock + 50
            self.nextPounceAt = self.clock + 1.2
        }
    }

    private func stopButterfly(say line: String?) {
        guard butterflyGame.running else { return }
        butterflyGame.stop()
        if mode == .butterfly { mode = .idle; then = nil }
        if let line = line {
            act("habit_look", say: line, for: 2.4) { [weak self] in self?.idle() }
        } else {
            idle()
        }
    }

    // MARK: typing reactions

    /// Bored? She pulls out her little laptop and types for a while, in bursts and pauses,
    /// on the desktop and in the notch. (Kiko no longer listens to the real keyboard.)
    func startWorking(seconds: Double = .random(in: 6...12)) {
        let end = Date().addingTimeInterval(seconds)
        var pauseUntil = Date.distantPast
        typingDemoTimer?.invalidate()
        let timer = Timer(timeInterval: 0.09, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = Date()
            if now >= end {
                self.typingDemoTimer?.invalidate()
                self.typingDemoTimer = nil
                return
            }
            if now < pauseUntil { return }
            if Double.random(in: 0..<1) < 0.04 { pauseUntil = now.addingTimeInterval(.random(in: 0.6...1.6)); return }  // thinking…
            if Double.random(in: 0..<1) < 0.55 { self.noteKeystroke() }
        }
        RunLoop.main.add(timer, forMode: .common)
        typingDemoTimer = timer
        noteKeystroke()
    }

    /// One (simulated) keystroke: tap the laptop keys in rhythm.
    func noteKeystroke() {
        lastTypingAt = clock
        typingStep += 1
        keyTimes.append(clock)
        keyTimes.removeAll { $0 < clock - 1.2 }
        if keyTimes.count > 24 { keyTimes.removeFirst(keyTimes.count - 24) }
        notch.noteTyping()
        guard !quiet && !meetingHidden else { return }
        switch mode {
        case .idle, .act, .sleep, .typing: break
        default: return
        }
        if mode != .typing {
            wake()
            typingEnteredAt = clock
            enter(.typing, for: 9999, pose: "typing_0", say: nil, then: nil)
        }
    }

    /// Test lab: a little work session right away.
    func testTypingDemo() {
        if mode == .hidden { show() }
        wake()
        startWorking(seconds: 8)
    }

    // MARK: test lab

    /// Runs one behaviour right away, for testing. Ids come from the Test lab menu.
    private func testReaction(_ name: String, say: String?, for secs: Double) {
        if mode == .hidden { show() }
        wake()
        act(name, say: say, for: secs) { [weak self] in self?.idle() }
    }

    func test(_ id: String) {
        switch id {
        case "media.dance":
            dance()
            return
        case "media.dance.stop":
            endDance(say: "that's enough dancing 😅")
            return
        case "laser.start":
            startLaser()
            return
        case "laser.stop":
            stopLaser(say: "aww, the laser went away 🥺")
            return
        case "butterfly.start":
            startButterfly()
            return
        case "butterfly.stop":
            stopButterfly(say: "the butterfly fluttered away 🦋")
            return
        case "reaction.sneeze":
            testReaction("sneeze", say: "achoo! 🤧", for: 2.2)
            return
        case "reaction.shock":
            testReaction("shock", say: "oh!! 😮", for: 2.2)
            return
        case "reaction.laugh":
            testReaction("laugh", say: "hehe! 😆", for: 2.4)
            return
        case "reaction.grumpy":
            testReaction("grumpy", say: "hmph! 😤", for: 2.4)
            return
        case "reaction.sleepy":
            testReaction("sleepy", say: "*yawn* … 😴", for: 2.8)
            return
        case "news.recap": recapNow()
        case "news.agent": testAgentUpdate()
        case "news.app": testAppUpdate()
        case "news.keys":
            let status = HotKeys.registered.map { "\($0.key) \($0.value ? "ready ✓" : "taken by another app ✗")" }.sorted().joined(separator: " · ")
            let line = "\(status) · \(HotKeys.presses) press\(HotKeys.presses == 1 ? "" : "es") so far"
            tell(line, urgent: false, seconds: 8, spoken: false)
        case "typing.demo":
            testTypingDemo()
            return
        case "notch.nowplaying":
            if mode == .hidden { show() }
            wake()
            act("turn_front", say: nowPlaying.statusLine, for: 8) { [weak self] in self?.idle() }
            return
        case "notch.show":
            notch.show(on: mouseScreen)
            return
        case "notch.hide":
            notch.hide()
            return
        case "notch.message":
            notch.show(on: mouseScreen)
            notch.post("Claude Code is done 🎋 (notch test)", seconds: 12)
            return
        case "notch.seek":
            notch.show(on: mouseScreen)
            notch.playHideAndSeek()
            return
        case "notch.snack":
            notch.show(on: mouseScreen)
            notch.playSnack()
            return
        case "notch.hop":
            notch.show(on: mouseScreen)
            notch.playHop()
            return
        case "notch.wake":
            notch.show(on: mouseScreen)
            notch.playWakeUp()
            return
        default:
            break
        }
        if mode == .hidden { show() }
        if id.hasPrefix("look.") || id.hasPrefix("sky.") || id.hasPrefix("fest.") || id.hasPrefix("energy.") { pretend(id); return }
        wake()
        switch id {
        case "win.peek": onWindow { self.startPeekOver() }
        case "win.dangle": onWindow { self.enter(.idle, for: 14, pose: ["dangle_1", "dangle_2"].randomElement()!, say: "legs dangling ♥", then: nil) }
        case "win.lie": onWindow { self.enter(.idle, for: 12, pose: "desk_ledge", say: nil, then: nil) }
        case "win.hang": onWindow { self.startHang() }
        case "win.hop": onWindow { self.idle() }
        case "win.jump":
            if let other = windowLedges().first(where: { $0.window != ledge.window }) { travel(to: other) { self.idle() } }
            else { act("turn_front", say: "open two windows for me 🪟🪟", for: 2.5) { self.idle() } }
        case "win.down": travel(to: ground) { self.idle() }
        case "bamboo.nap": forceBranch = true; climbBamboo(fast: true)
        case "bamboo.view": forceBranch = false; climbBamboo(fast: true)
        case "food.apple": apple()
        case "food.bamboo": feed()
        case "play.tail": toGround { self.chaseTail() }
        case "play.roll": toGround { self.rollOver() }
        case "play.yawn": act("habit_yawn", say: "*yaaawn*", for: 2.5) { self.idle() }
        case "play.scratch": act("habit_scratch", say: nil, for: 2.5) { self.idle() }
        case "play.look": act("habit_look", say: "hm?", for: 2.5) { self.idle() }
        case "play.purr": burst(.heart, 4); act("mood_purr", say: "purrrr ♥", for: 2.5) { self.idle() }
        case "play.edge": peekFromScreenEdge()
        case "play.sniff": toGround { [weak self] in
            guard let self = self, !Sprites.sniff.isEmpty else { return }
            let f = Sprites.sniff
            self.actAnim([f[0], f[1], f[2], f[1], f[2]], rate: 2.4, once: true, say: "sniff sniff…", for: 2.3) { [weak self] in
                self?.act(f[3], say: "smells like bamboo!", for: 1.6) { [weak self] in self?.idle() }
            }
        }
        case "play.trot": toGround { [weak self] in
            guard let self = self else { return }
            let far = self.foot.x < (self.ground.minX + self.ground.maxX) / 2 ? self.ground.maxX - self.unit : self.ground.minX + self.unit
            self.walk(to: far) { [weak self] in self?.idle() }
        }
        case "play.ball":
            mode = .held
            throwBall(CGVector(dx: (foot.x > area.midX ? -1 : 1) * CGFloat.random(in: 1300...2000), dy: CGFloat.random(in: 700...1200)))
        case "play.stretch": act("desk_stretch", say: "mmmh", for: 2.5) { self.idle() }
        case "game.hide": startHideAndSeek()
        case "game.leaves": startLeafGame()
        case "game.tug": startTug()
        case "life.sleep":
            enter(.sleep, for: 6, pose: "life_curl", say: "z z z (pretending you're away)", then: { [weak self] in
                self?.act("life_startled", say: "! you're back!", for: 1.4) { self?.act("desk_wave", say: "missed you ♥", for: 2.2) { self?.idle() } }
            })
        case "life.bye": hide(for: 0.25)
        case "life.greet":
            let d = UserDefaults.standard
            for k in ["fest", "morning", "lunch", "evening", "late"] { d.removeObject(forKey: todayKey(k)) }
            lastSky = nil
            decide()
        case "life.reminder":
            Reminders.add("this is a test reminder ⏰", in: 10.0 / 60.0)
            act("turn_front", say: "ok! reminding you in 10 seconds", for: 2.5) { self.idle() }
        case "life.done": alert(kind: "done", message: "Claude Code is done 🎋 (test)")
        case "life.needs": alert(kind: "needs", message: "Claude Code needs you! (test)")
        default: break
        }
    }

    /// Test lab switches: pretend battery, energy, weather or festival.
    private func pretend(_ id: String) {
        switch id {
        case "look.charged": testLook = .charged; burst(.zap, 8); act("mood_charged", say: "zap! ⚡ (pretend charging)", for: 2) { self.idle() }
        case "look.low": testLook = .low; act("mood_tired", say: "running low… 🪫 (pretend)", for: 2.5) { self.idle() }
        case "look.real": testLook = nil; idle()
        case "energy.empty": stats.energy = 5; askForFood()
        case "energy.full": stats.energy = 100; stats.hunger = 10; act("mood_charged", say: "full of energy! 🎋", for: 2) { self.idle() }
        case "sky.rain": testSky = .rain; lastSky = nil; restKey = ""; decide()
        case "sky.snow": testSky = .snow; lastSky = nil; restKey = ""; decide()
        case "sky.storm": testSky = .storm; lastSky = nil; restKey = ""; decide()
        case "sky.clear": testSky = .clear; lastSky = nil; restKey = ""; idle()
        case "sky.real": testSky = nil; restKey = ""; idle()
        case "fest.christmas", "fest.newyear", "fest.thanks", "fest.redpanda":
            let map: [String: Festival] = ["fest.christmas": .christmas, "fest.newyear": .newYear, "fest.thanks": .thanksgiving, "fest.redpanda": .redPandaDay]
            testFestival = map[id]
            UserDefaults.standard.removeObject(forKey: todayKey("fest"))
            restKey = ""
            decide()
        case "fest.real": testFestival = nil; restKey = ""; idle()
        default: break
        }
    }

    /// Does `f` on a window, hopping up to the front window first if needed.
    private func onWindow(_ f: @escaping () -> Void) {
        if ledge.window != nil { f(); return }
        if let w = windowLedges().first { travel(to: w) { f() } }
        else { act("turn_front", say: "open a window for me first 🪟", for: 2.5) { [weak self] in self?.idle() } }
    }

    // MARK: choosing what to do

    private func todayKey(_ k: String) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "kiko.said.\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0).\(k)"
    }

    /// Something to say for today, once: a festival, a time-of-day hello, or the weather.
    private func momentToSay() -> (String, Bool)? {
        let d = UserDefaults.standard
        if let f = festival, !d.bool(forKey: todayKey("fest")) {
            d.set(true, forKey: todayKey("fest"))
            return (Moments.greeting(for: f), true)
        }
        let hour = Calendar.current.component(.hour, from: Date())
        if let g = Moments.timeGreeting(hour: hour), !d.bool(forKey: todayKey(g.key)) {
            d.set(true, forKey: todayKey(g.key))
            return (g.text, false)
        }
        if let sky = self.sky, sky != lastSky {
            lastSky = sky
            let city = weather.city ?? "here"
            switch sky {
            case .rain: return ("it's raining in \(city) ☔", false)
            case .snow: return ("it's snowing in \(city)! ❄️", true)
            case .storm: return ("there's a storm in \(city) ⛈️ eep", false)
            case .clear where (weather.tempC ?? 15) > 27: return ("so warm in \(city) today ☀️", false)
            case .fog: return ("so foggy in \(city) 🌫️", false)
            default: break
            }
            if let t = weather.tempC, t < 3 { return ("brr, it's \(Int(t))° in \(city) 🥶", false) }
        }
        return nil
    }

    private func decide() {
        if meeting { meetingIdle(); return }
        // Make sure she hops up onto a window regularly, even if she's feeling lazy.
        if nextWindowTripAt == 0 { nextWindowTripAt = clock + KikoMovement.windowGap }
        if nextButterflyAt == 0 { nextButterflyAt = clock + 300 }
        if wander, ledge.window == nil, clock >= nextWindowTripAt,
           let w = windowLedges().randomElement() {
            nextWindowTripAt = clock + KikoMovement.windowGap
            travel(to: w) { [weak self] in self?.arrivedOnWindow() }
            return
        }
        if let moment = momentToSay() {
            let (line, party) = moment
            if party { burst(.confetti, 26) }
            act(party ? "desk_wave" : "turn_front", say: line, for: 3.4) { [weak self] in self?.idle() }
            return
        }
        if tooTired {
            // no energy: she mostly stays where she is, now and then asking to be fed
            if clock >= nextFeedMeLine {
                nextFeedMeLine = clock + .random(in: 20...35)
                askForFood()
            } else {
                enter(.idle, for: .random(in: 5...9), pose: Bool.random() ? "life_curl" : "mood_tired", say: nil, then: nil)
            }
            return
        }
        let hour = Calendar.current.component(.hour, from: Date())
        let late = KikoMovement.isSleepyHour(hour)
        let sleepy = (look == .low && Int.random(in: 0..<2) == 0) || (late && Int.random(in: 0..<3) == 0)
        if sleepy {
            // Doze off visibly first, then curl up for the nap.
            nap()      // dozes off visibly first (see nap)
            return
        }
        if stats.energy < 30, Int.random(in: 0..<3) == 0 {
            act("desk_sit", say: "getting tired… some bamboo? 🎋", for: 3) { [weak self] in self?.idle() }
            return
        }
        if stats.hunger > 85, Int.random(in: 0..<3) == 0 {
            act("grumpy", say: "my tummy is rumbling… 🎋", for: 3) { [weak self] in self?.idle() }
            return
        }
        guard wander else { idleMoment(); return }
        // Every so often she lets a butterfly loose all on her own.
        if KikoMovement.allows(.butterflies), !butterflyGame.running, clock >= nextButterflyAt,
           Double.random(in: 0..<1) < 0.05 * KikoMovement.energy {
            nextButterflyAt = clock + Double.random(in: 600...900) / KikoMovement.energy
            startButterfly()
            return
        }
        if Double.random(in: 0..<1) < 0.15 { idle(); return }   // sometimes she just keeps walking
        if ledge.window != nil { decideOnWindow() } else { decideOnGround() }
    }

    private func decideOnGround() {
        // Weighted, so each choice can be switched off or made rarer in Settings → Movement.
        var options: [(Double, () -> Void)] = [(0.55, { [weak self] in self?.idleMoment() })]
        let windowWeight = KikoMovement.windowVisits >= 2 ? 0.14 : 0.05
        if windowAdventures, let w = windowLedges().randomElement() {
            options.append((windowWeight, { [weak self] in
                guard let self = self else { return }
                self.nextWindowTripAt = self.clock + KikoMovement.windowGap
                self.travel(to: w) { [weak self] in self?.arrivedOnWindow() }
            }))
        }
        if KikoMovement.allows(.climbing) { options.append((0.08, { [weak self] in self?.climbBamboo() })) }
        if KikoMovement.allows(.edgePeek) { options.append((0.07, { [weak self] in self?.peekFromScreenEdge() })) }
        options.append((0.16, { [weak self] in self?.idle() }))     // she'd rather just keep roaming
        pickWeighted(options)()
    }

    private func pickWeighted(_ options: [(Double, () -> Void)]) -> () -> Void {
        let total = options.reduce(0) { $0 + $1.0 }
        var r = Double.random(in: 0..<max(total, 0.0001))
        for (w, f) in options {
            if r < w { return f }
            r -= w
        }
        return options.last?.1 ?? {}
    }

    private func peekFromScreenEdge() {
        let poseName = Sprites.peek.first ?? "desk_peek"
        let s = Sprites.get(poseName)
        toGround { [weak self] in
            guard let self = self else { return }
            self.walk(to: self.ground.minX) { [weak self] in
                guard let self = self else { return }
                self.facingLeft = false
                self.foot.x = self.area.minX + s.units.width * self.unit * 0.5 - 3   // her edge lines up with the screen edge
                self.peekStart = self.clock
                self.enter(.peek, for: Sprites.peek.isEmpty ? .random(in: 2.5...3.8) : .random(in: 3.6...4.6), pose: poseName, say: nil, then: nil)
            }
        }
    }

    /// On top of a window: the roaming happens in `stroll`; these are the little
    /// reactions she stops for now and then — lounge, peek, hop across or slip down.
    private func decideOnWindow() {
        let others = windowLedges().filter { $0.window != ledge.window }
        switch Double.random(in: 0..<1) {
        case ..<0.44:
            idleMoment()
        case ..<0.66:
            startPeekOver()
        case ..<0.80:
            if let w = others.randomElement() { travel(to: w) { [weak self] in self?.arrivedOnWindow() } }
            else { idle() }
        case ..<0.90:
            travel(to: ground) { [weak self] in self?.idle() }
        default:
            if KikoMovement.allows(.slipping) {
                startHang(say: ["oops!", "whoa! help!", "slippery!", "eep!"].randomElement()!)
            } else { idleMoment() }
        }
    }

    private func arrivedOnWindow() {
        idle()
    }

    /// Ducks down behind the window's top edge, then peeks over it: ears, then eyes and paws, then a little wave.
    private func startPeekOver() {
        facingLeft = false
        peekStart = clock
        peekSmooth = 0
        foot.y = ledge.y
        enter(.peekOver, for: .random(in: 4...7), pose: "peek_new_0", say: nil) { [weak self] in
            guard let self = self else { return }
            self.foot.y = self.ledge.y
            self.triggerSquash(-0.08)
            self.act("hop_5", say: nil, for: 0.25) { self.idle() }    // climbs back up onto the edge
        }
    }

    /// She slips off the window edge, hangs on kicking, then pulls herself back up.
    private func startHang(say line: String = "whoa! help!") {
        facingLeft = false
        hangStart = clock
        foot.y = ledge.y
        enter(.hang, for: 3.2, pose: "hang_1", say: line) { [weak self] in
            guard let self = self else { return }
            self.triggerSquash(-0.08)
            self.act("hop_5", say: "phew!", for: 0.5) { self.idle() }
        }
    }

    private func idleMoment() {
        // playtime (only on the ground, and only with energy to spare)
        if KikoMovement.allows(.tailPlay), ledge.window == nil, !tooTired, look != .low,
           Double.random(in: 0..<1) < 0.2 * KikoMovement.energy {
            let play = ["tail", "roll"].filter { $0 != lastPlay }.randomElement() ?? "roll"
            if clock - (momentUsedAt["play." + play] ?? -999) > 240 {
                lastPlay = play
                momentUsedAt["play." + play] = clock
                if play == "tail" { chaseTail() } else { rollOver() }
                return
            }
        }
        var moments: [(String, String?)] = [("life_groom", nil), ("desk_stretch", "mmmh"), ("desk_wave", "hi!"),
                                             ("habit_look", "hm?"), ("habit_yawn", "*yaaawn*"),
                                             ("habit_scratch", nil), ("mood_purr", nil)]
        if ledge.window == nil, !Sprites.sniff.isEmpty {
            moments.append(("sniff", ["hm? what's this…", "sniff sniff…", "smells like bamboo!"].randomElement()!))
        }
        if ledge.window == nil { moments.append(("work", ["*working hard*", "busy busy 💻", "just one more email…"].randomElement()!)) }
        if look == .charged { moments += [("mood_charged", "i'm full of energy! ⚡"), ("jump", "wheee! ⚡")] }
        if look == .low { moments = [("mood_tired", "so sleepy… 🪫"), ("habit_yawn", "*yawn*"), ("life_groom", nil)] }
        // Prefer moments she hasn't done for a while (90 s), never the same twice in a row.
        let fresh = moments.filter { $0.0 != lastMomentPose && clock - (momentUsedAt[$0.0] ?? -999) > 90 }
        let pool = fresh.isEmpty ? moments.filter { $0.0 != lastMomentPose } : fresh
        let m = (pool.isEmpty ? moments : pool).randomElement()!
        lastMomentPose = m.0
        momentUsedAt[m.0] = clock
        let line = KikoMovement.chatter(m.1)
        if m.0 == "sniff" {
            // Nose down, a few curious sniffs, then pops up happy.
            let f = Sprites.sniff
            actAnim([f[0], f[1], f[2], f[1], f[2]], rate: 2.4, once: true, say: "sniff sniff…", for: 2.3) { [weak self] in
                self?.act(f[3], say: line, for: 1.6) { [weak self] in self?.idle() }
            }
            return
        }
        if m.0 == "work" {
            view.bubble = line
            startWorking()
            return
        }
        if m.0 == "jump" {
            // A real little hop in place, not a mid-air frame held on the ground.
            burst(.zap, 6)
            view.bubble = line
            hop(to: foot, landing: ledge) { [weak self] in self?.idle() }
            return
        }
        act(m.0, say: line, for: .random(in: 2.2...3.5)) { [weak self] in self?.idle() }
    }

    /// Spots her own tail, spins after it, catches it and hugs it.
    private func chaseTail() {
        act("play_look", say: KikoMovement.chatter(["hm? my tail!", "is that… my tail?", "tail! TAIL!"].randomElement()!), for: 0.9) { [weak self] in
            guard let self = self else { return }
            self.actAnim(["play_spin", "play_look"], rate: 2.4, say: nil, for: 1.8) {
                // Spinning all that time leaves her dizzy: wobble through the
                // two dizzy frames before catching her tail.
                self.actAnim(["dizzi_1", "dizzi_2"], rate: 1.6, say: KikoMovement.chatter(["so dizzy… 😵‍💫", "whoa… spinning…", "dizzy dizzy…"].randomElement()!), for: 2.2) {
                    self.act("play_hug", say: KikoMovement.chatter(["got it! ♥", "gotcha! ♥", "mine! ♥"].randomElement()!), for: 2) { self.idle() }
                }
                self.spinning = false
            }
            self.spinning = true
        }
    }

    /// Tips over, wiggles on her back with her paws in the air, rolls back up.
    private func rollOver() {
        act("play_tip", say: nil, for: 0.5) { [weak self] in
            guard let self = self else { return }
            self.act("play_back", say: KikoMovement.chatter(["wheee ♥", "rolly rolly ♥", "hehe ♥"].randomElement()!), for: 2) {
                self.act("play_up", say: nil, for: 0.8) { self.idle() }
            }
        }
    }

    // MARK: input

    private func clicked(_ count: Int) {
        stats.bump(\.pets)
        if mode == .hiding { foundKiko(byUser: true); return }
        stats.joy += 6; stats.clamp()
        if tooTired && mode == .sleep { sleptForIdle = false; askForFood(); return }
        if mode == .sleep || mode == .branch {
            sleptForIdle = false
            let onBranch = mode == .branch
            act(onBranch ? "life_sleep_branch" : (Sprites.has("sw_5") ? "sw_5" : "life_curl"), say: "five more minutes…", for: 2) { [weak self] in
                if onBranch { self?.startSlide() } else { self?.idle() }
            }
            return
        }
        if mode == .climb || mode == .slide || mode == .hidden || mode == .game { return }
        if tooTired && mode != .peekOver { askForFood(); return }
        if mode == .peekOver { view.bubble = "hehe"; until = max(until, clock + 3); return }
        if mode == .hang || mode == .tug { return }
        if count >= 2 {
            hop(to: foot, landing: ledge) { [weak self] in self?.act("turn_front", say: "boing!", for: 1.4) { self?.idle() } }
            return
        }
        if view.bubble != nil, mode == .act { idle(); return }
        if ledge.window == nil && Int.random(in: 0..<5) == 0 { burst(.heart, 2); rollOver(); return }
        let r: [(String, String?)] = [("mood_purr", "♥"), ("life_groom", "*shy*"), ("desk_wave", "hehe"), ("life_startled", "!")]
        let p = r.randomElement()!
        burst(.heart, 2)
        triggerSquash(-0.09)
        act(p.0, say: p.1, for: 1.8) { [weak self] in self?.idle() }
    }

    private func grabbed() {
        if mode == .hiding || mode == .game || mode == .tug { return }
        bambooTrip = false
        mode = .held
        heldSince = clock
        lastDragAt = -10
        if Sprites.has("held_1") {
            // Hang from the pointer by the scruff: the top of her head just under the cursor.
            pose = "held_1"
            let m = NSEvent.mouseLocation
            let h = Sprites.get("held_1").units.height * unit
            foot = CGPoint(x: m.x, y: m.y - h * 0.86)
            place()
        } else {
            pose = "life_startled"
        }
        view.bubble = "hey!"
    }

    private func dragged(_ d: CGPoint) {
        guard mode == .held else { return }
        foot.x += d.x; foot.y += d.y
        if hypot(d.x, d.y) > 1.5 { lastDragAt = clock }
        place()
    }

    private func dropped(_ v: CGVector) {
        guard mode == .held else { return }
        if hypot(v.dx, v.dy) > 700 { throwBall(v); return }      // a flick: she becomes a ball
        // put down right on a window's top edge: she stays there
        if let l = windowLedges().first(where: { foot.x >= $0.minX - unit * 0.5 && foot.x <= $0.maxX + unit * 0.5 && abs(foot.y - $0.y) < unit * 0.35 }) {
            ledge = l
            foot.y = l.y
            foot.x = min(max(foot.x, l.minX), l.maxX)
            stats.bump(\.windowVisits)
            lostWindowChecks = 0
            restKey = ""
            triggerSquash(-0.10)
            act("hop_5", say: nil, for: 0.25) { [weak self] in self?.act("turn_front", say: "nice view!", for: 1.4) { self?.idle() } }
            return
        }
        if let l = windowLedges().first(where: { foot.x >= $0.minX - unit * 0.5 && foot.x <= $0.maxX + unit * 0.5 && foot.y < $0.y && foot.y > $0.y - unit * 1.3 }) {
            ledge = l
            foot.x = min(max(foot.x, l.minX), l.maxX)
            lostWindowChecks = 0
            startHang(say: "caught it!")
            return
        }
        fall()
    }

    /// Curls into a ball and flies off with the speed you threw her at.
    private func throwBall(_ v: CGVector) {
        let speed = hypot(v.dx, v.dy), cap: CGFloat = 2800
        let k = speed > cap ? cap / speed : 1
        ballV = CGVector(dx: v.dx * k, dy: v.dy * k)
        let r = Sprites.get(ballSprite).units.height * unit / 2
        ballC = CGPoint(x: foot.x, y: foot.y + r)
        ballRot = 0
        ballStart = clock
        ballStill = 0
        ballBounces = 0
        ledge = ground
        mode = .ball
        pose = ballSprite
        view.bubble = "wheee!"
        stats.joy += 5; stats.clamp()
    }

    private func ballBounced() {
        ballBounces += 1
        if ballBounces == 2 { view.bubble = ["boing!", "bouncy!", "weee!"].randomElement()! }
        if ballBounces == 4 { view.bubble = nil }
    }

    private func uncurl() {
        view.rotation = 0
        ledge = ground
        foot = CGPoint(x: min(max(ballC.x, ground.minX), ground.maxX), y: ground.y)
        actAnim(["dizzi_1", "dizzi_2"], rate: 1.6, say: "so dizzy… 😵‍💫", for: 2.2) { [weak self] in self?.idle() }
    }

    /// Cursor moving back and forth over Kiko (no click) = stroking. She purrs and hearts float up.
    private func checkStroke(over: Bool) {
        let m = NSEvent.mouseLocation
        guard over, NSEvent.pressedMouseButtons == 0, mode != .held, mode != .hiding, mode != .game else {
            strokeDir = 0; strokeLastX = m.x
            return
        }
        let dx = m.x - strokeLastX
        if abs(dx) > 3 {
            let dir: CGFloat = dx > 0 ? 1 : -1
            if strokeDir != 0 && dir != strokeDir { strokeTurns.append(clock) }
            strokeDir = dir
            strokeLastX = m.x
        }
        strokeTurns.removeAll { clock - $0 > 1.6 }
        guard strokeTurns.count >= 3 else { return }
        if clock > purrUntil {   // starting to purr
            stats.joy += 4; stats.clamp()
            if mode == .sleep || mode == .branch {
                view.bubble = "purr… z z ♥"
            } else if mode == .idle || mode == .act || mode == .peek || mode == .peekOver {
                act("mood_purr", say: tooTired ? "purr… but feed me 🎋" : ["purrrr ♥", "mmm, that's nice ♥", "more please ♥"].randomElement()!, for: 1.6) { [weak self] in self?.idle() }
            }
        } else if mode == .act { until = max(until, clock + 0.8) }
        purrUntil = clock + 0.9
        if Int.random(in: 0..<6) == 0 { burst(.heart, 1) }
    }

    // MARK: particles

    private func spawn(_ k: Particle.Kind) -> Particle {
        let b = view.bounds
        let top = b.height - 4
        switch k {
        case .heart:
            return Particle(kind: k, p: CGPoint(x: b.midX + .random(in: -unit * 0.3...unit * 0.3), y: unit * 0.75), v: CGVector(dx: .random(in: -12...12), dy: .random(in: 40...65)),
                            life: 1.6, maxLife: 1.6, size: .random(in: 6...9))
        case .sparkle, .zap:
            return Particle(kind: k, p: CGPoint(x: b.midX + .random(in: -unit * 0.55...unit * 0.55), y: .random(in: unit * 0.15...unit * 0.95)), v: CGVector(dx: 0, dy: .random(in: 6...18)),
                            life: .random(in: 0.6...1.1), maxLife: 1.1, size: .random(in: 3...6), rot: .random(in: 0...45))
        case .rain:
            return Particle(kind: k, p: CGPoint(x: .random(in: 0...b.width), y: top), v: CGVector(dx: -40, dy: -380), life: 1.2, maxLife: 1.2, size: .random(in: 8...13))
        case .snow:
            return Particle(kind: k, p: CGPoint(x: .random(in: 0...b.width), y: top), v: CGVector(dx: .random(in: -10...10), dy: .random(in: -38 ... -22)), life: 7, maxLife: 7, size: .random(in: 2.5...5))
        case .leaf, .petal:
            return Particle(kind: k, p: CGPoint(x: .random(in: 0...b.width), y: top), v: CGVector(dx: .random(in: -25...10), dy: .random(in: -45 ... -28)), life: 7, maxLife: 7,
                            size: .random(in: 7...11), rot: .random(in: 0...360), spin: .random(in: -90...90), hue: .random(in: 0...1))
        case .firefly:
            return Particle(kind: k, p: CGPoint(x: .random(in: 0...b.width), y: .random(in: unit * 0.2...unit * 1.3)), v: CGVector(dx: .random(in: -10...10), dy: .random(in: -6...10)),
                            life: .random(in: 3...6), maxLife: 6, size: 2.6)
        case .note:
            let life = Double.random(in: 1.8...2.4)
            return Particle(kind: k, p: CGPoint(x: b.midX + .random(in: -unit * 0.75...unit * 0.75), y: unit * 1.0),
                            v: CGVector(dx: .random(in: -24...24), dy: .random(in: 26...48)),
                            life: life, maxLife: life, size: .random(in: 6...10),
                            rot: .random(in: -15...15), spin: .random(in: -30...30), hue: .random(in: 0.68...0.9))
        case .confetti:
            return Particle(kind: k, p: CGPoint(x: b.midX + .random(in: -unit...unit), y: unit * 1.2), v: CGVector(dx: .random(in: -90...90), dy: .random(in: 60...160)),
                            life: 2.6, maxLife: 2.6, size: .random(in: 5...8), rot: .random(in: 0...360), spin: .random(in: -300...300), hue: .random(in: 0...1))
        }
    }

    private func burst(_ k: Particle.Kind, _ n: Int) {
        for _ in 0..<n { particles.append(spawn(k)) }
    }

    /// Emits about `perSecond` particles of a kind, carrying fractions between frames.
    private func emit(_ k: Particle.Kind, _ perSecond: Double, _ dt: Double) {
        let c = (emitCarry[k] ?? 0) + perSecond * dt
        let n = Int(c)
        emitCarry[k] = c - Double(n)
        for _ in 0..<n { particles.append(spawn(k)) }
    }

    /// Weather, seasons, festivals and charging, shown as particles around Kiko.
    private func ambience(_ dt: Double) {
        let hour = Calendar.current.component(.hour, from: Date())
        let night = hour >= 20 || hour < 5
        let fest = festival
        switch sky {
        case .rain?: emit(.rain, 22, dt)
        case .storm?: emit(.rain, 34, dt)
        case .snow?: emit(.snow, 5, dt)
        default:
            switch Moments.season() {
            case .autumn: emit(.leaf, 0.35, dt)
            case .spring: emit(.petal, 0.35, dt)
            case .summer: if night { emit(.firefly, 0.5, dt) }
            case .winter: if snowEnabled { emit(.snow, 1.2, dt) }   // opt-in only; no default snow
            }
        }
        if fest == .newYear || (fest == .newYearsEve && hour >= 18) { emit(.confetti, 1.5, dt) }
        if look == .charged { emit(.sparkle, 2.2, dt); emit(.zap, 0.25, dt) }

        for i in particles.indices {
            particles[i].life -= dt
            var v = particles[i].v
            switch particles[i].kind {
            case .snow, .leaf, .petal: v.dx += CGFloat(sin(clock * 1.7 + Double(i))) * 14 * CGFloat(dt)
            case .firefly: v.dx += CGFloat.random(in: -30...30) * CGFloat(dt); v.dy += CGFloat.random(in: -30...30) * CGFloat(dt)
            case .confetti: v.dy -= 220 * CGFloat(dt)
            default: break
            }
            particles[i].v = v
            particles[i].p.x += v.dx * CGFloat(dt)
            particles[i].p.y += v.dy * CGFloat(dt)
            particles[i].rot += particles[i].spin * CGFloat(dt)
        }
        particles.removeAll { $0.life <= 0 || $0.p.y < -10 }
        if particles.count > 160 { particles.removeFirst(particles.count - 160) }
        view.particles = particles
    }

    // MARK: the loop

    private func tick(at now: CFTimeInterval) {
        lastFrameWall = CACurrentMediaTime()
        let dt = min(0.05, now - last)
        last = now
        guard dt > 0 else { return }
        clock += dt
        paceNow = KikoPace.multiplier
        slowClock += dt
        if slowClock > 0.5 { slowClock = 0; slowChecks() }
        // Roll the journal over at midnight even while she's hidden or on a call.
        if stats.newDayIfNeeded() { stats.save() }

        if mode == .hidden || quiet || meetingHidden {
            if mode == .hidden, let t = hiddenUntil, Date() >= t { show() }
            if !window.ignoresMouseEvents { window.ignoresMouseEvents = true }
            return
        }

        stats.addTime(dt)
        stats.hunger += dt * 0.009
        stats.joy -= dt * 0.004
        // energy only comes from food: it drains slowly at rest and faster when she's busy
        var drain = 0.012
        switch mode {
        case .sleep, .branch: drain = 0.004
        case .walk: drain = running ? 0.25 : 0.06
        case .climb, .slide: drain = 0.2
        case .hop, .game, .tug, .hang: drain = 0.15
        default: break
        }
        stats.energy -= dt * drain
        stats.clamp()
        saveClock += dt
        if saveClock > 30 { saveClock = 0; stats.save() }
        // Follow a moving window every frame; otherwise she lags behind it.
        rideWindow()
        if ledge.window != nil { lastWindowAt = clock }
        // Keep the butterfly fluttering while she pounces (hop mode) too.
        if butterflyGame.running, mode != .butterfly { butterflyGame.step(dt, kiko: foot) }

        stepSpring(dt)
        var sprite = pose
        var lift: CGFloat = 0
        var shake: CGFloat = 0
        var tilt: CGFloat = 0
        var poseSquash: CGFloat = 0
        let expired = clock >= until
        var clip: NSRect? = nil
        let b = view.bounds

        switch mode {
        case .idle where tooTired:
            let tiredBreath = breathing(rate: 1.7, depth: 0.032, liftAmp: 0.5)
            lift = tiredBreath.lift
            poseSquash = tiredBreath.squash + CGFloat(sin(clock * 0.9)) * 0.008
            if expired { idle() }

        case .idle:
            // Cursor distance drives breathing excitement in the normal case.
            let mouseLoc = NSEvent.mouseLocation
            let mdx = mouseLoc.x - foot.x, mdy = mouseLoc.y - (foot.y + unit * 0.45)
            let mdist = hypot(mdx, mdy)
            let excite: CGFloat = mdist < unit * 1.7 ? max(0, 1 - mdist / (unit * 1.7)) : 0
            switch look {
            case .charged:
                // Charged: a little quicker, deeper breathing (no nonstop bouncing).
                let chargedBreath = breathing(rate: 3.9, depth: 0.045, liftAmp: 1.4)
                lift = chargedBreath.lift
                poseSquash = chargedBreath.squash
            case .low:
                let lowBreath = breathing(rate: 2.0, depth: 0.028, liftAmp: 0.6)
                lift = lowBreath.lift
                poseSquash = lowBreath.squash
            case .normal:
                let breath = breathing(rate: 3.4 * (1 + 0.45 * Double(excite)),
                                       depth: 0.038 * (1 + 0.5 * excite),
                                       liftAmp: 1.1 + 1.3 * excite)
                lift = breath.lift + mdy * 0.012 * excite
                poseSquash = breath.squash
                // Slow, irregular postural drift instead of a perfect sine.
                tilt = (CGFloat(sin(clock * 0.9)) + CGFloat(sin(clock * 0.37 + 1.2)) * 0.6) * 0.6
                if pose == "dangle_1", !Sprites.swing.isEmpty {
                    // Real leg-swing frames: forward, back, forward, back.
                    sprite = Sprites.swing[Int(clock * 2.6) % Sprites.swing.count]
                    lift = 0
                    tilt = CGFloat(sin(clock * 1.3)) * 1.2
                } else if pose == "dangle_1" {
                    lift = abs(CGFloat(sin(clock * 2.8))) * 1.8
                    tilt = CGFloat(sin(clock * 2.8)) * 3.2
                    poseSquash += CGFloat(sin(clock * 2.8 + 0.7)) * 0.02
                } else if pose == "dangle_2" || pose == "desk_ledge" {
                    tilt = CGFloat(sin(clock * 1.6)) * 2.0
                }
            }
            // Living idle sequencer for EVERY look (charged/low included):
            // anchor-based micro-reactions (ear twitches, paw taps, head
            // bobs), breathing/drowsy sequences, and rare behavioral
            // reactions — always returning to the neutral anchor frame.
            if pose == "desk_sit" {
                sprite = idleSequenceSprite()
            }
            // Break up sits with a tiny living action. Due a few seconds
            // into each sit, then rescheduled well into the future if skipped.
            // Reactions join the pool when her state calls for them.
            if look != .low, clock >= nextMicroActAt {
                nextMicroActAt = clock + Double.random(in: 30...50) / KikoMovement.energy
                if clock - idleEnteredAt > 2.5, Double.random(in: 0..<1) < 0.45 {
                    var pool = ["habit_scratch", "habit_yawn", "desk_stretch", "habit_look", "idle_tilt", "sneeze"]
                    if stats.joy > 55 { pool.append("laugh") }
                    if stats.hunger > 55 { pool.append("grumpy") }
                    if stats.energy < 45 { pool.append("sleepy") }
                    let pick = pool.filter { $0 != lastMicroAct }.randomElement() ?? "habit_look"
                    lastMicroAct = pick
                    let dur: Double = pick == "sleepy" ? 2.8 : (pick == "sneeze" ? 2.2 : 1.8)
                    act(pick, say: nil, for: dur) { [weak self] in self?.idle() }
                }
            }
            if look != .low && KikoMovement.allows(.cursor) {
                let dx = mdx, dist = mdist
                if dist < unit * 2.2 && abs(dx) > unit * 0.25 {
                    let wantLeft = dx < 0
                    if wantLeft != facingLeft {
                        facingLeft = wantLeft
                        triggerSquash(-0.015)
                    }
                }
                // The cursor resting a little way off on her level: she walks over to it.
                if hypot(mouseLoc.x - cursorLastPos.x, mouseLoc.y - cursorLastPos.y) > 3 {
                    cursorLastPos = mouseLoc
                    cursorStillSince = clock
                }
                let level = mouseLoc.y > ledge.y - unit * 0.4 && mouseLoc.y < ledge.y + unit * 2.2
                // Only a cursor that has just come to rest (not one parked while you type), once per spot.
                if level, abs(dx) > unit * 1.3, abs(dx) < unit * 6,
                   clock - cursorStillSince > 0.7, clock - cursorStillSince < 4,
                   cursorLastPos != cursorVisitedPos, clock - lastCursorVisit > 20, clock - idleEnteredAt > 1.2,
                   NSEvent.pressedMouseButtons == 0, !meeting, !tooTired {
                    lastCursorVisit = clock
                    cursorVisitedPos = cursorLastPos
                    let stopX = mouseLoc.x - (dx > 0 ? 1 : -1) * unit * 0.7
                    if stopX > ledge.minX, stopX < ledge.maxX {
                        walk(to: stopX) { [weak self] in
                            guard let self = self else { return }
                            self.facingLeft = NSEvent.mouseLocation.x < self.foot.x
                            self.act(Bool.random() ? "habit_look" : "desk_wave",
                                     say: KikoMovement.chatter(["hm? what's this?", "*sniff sniff*", "hi there!", "ooh, a pointer!"].randomElement()!),
                                     for: 1.6) { self.idle() }
                        }
                        break
                    }
                }
                let peerDown = ledge.window != nil && mouseLoc.y < ledge.y - 8 && mouseLoc.y > ledge.y - unit * 1.8 && abs(dx) < unit * 1.2
                if peerDown != wasPeeringDown {
                    wasPeeringDown = peerDown
                    triggerSquash(-0.05)
                }
                if peerDown {
                    sprite = "dangle_2"
                    tilt = 2.5
                } else if dist < unit * 0.95 && NSEvent.pressedMouseButtons == 0 && strokeTurns.isEmpty && !meeting &&
                            clock - idleEnteredAt > 1.5 && clock - lastCursorReact > 25 {
                    lastCursorReact = clock
                    nextReactAt = clock + .random(in: 10...15)
                    triggerSquash(0.06)
                    if ledge.window != nil {
                        if Bool.random() {
                            act("desk_wave", say: KikoMovement.chatter(["hi!", "nice view!", "whatcha working on?", "oh, hello", "hehe 👀"].randomElement()!), for: 1.7) { [weak self] in self?.idle() }
                        } else {
                            act("habit_look", say: KikoMovement.chatter(["hm?", "what's up there?", "*sniff*"].randomElement()!), for: 1.6) { [weak self] in self?.idle() }
                        }
                    } else if Int.random(in: 0..<2) == 0 {
                        act("habit_look", say: KikoMovement.chatter(["hm?", "oh! hi", "what's that?", "*sniff sniff*"].randomElement()!), for: 1.5) { [weak self] in self?.idle() }
                    }
                }
            }
            if let t = weather.tempC, t < 2 {
                // Shivers come in short bursts, not a constant buzz.
                if clock >= nextShiverAt { shiverUntil = clock + 1.1; nextShiverAt = clock + .random(in: 7...14) }
                if clock < shiverUntil { shake = CGFloat(sin(clock * 22)) * 0.6 }
            }
            if expired { idle() }

        case .walk:
            let dx = targetX - foot.x
            let dist = abs(dx)
            if dist > 1 { facingLeft = dx < 0 }
            // Signed velocity: accelerate toward the (braked) desired speed.
            // A reversal decelerates through zero instead of flipping instantly.
            let brake = min(1.0, max(0.15, dist / (unit * 0.45)))
            let desiredVelocity: CGFloat = (dx < 0 ? -1 : 1) * speed * brake
            let accel: CGFloat = running ? 1600 : 850
            let dv = desiredVelocity - walkSpeedCur
            let maxDv = accel * CGFloat(dt)
            walkSpeedCur += min(maxDv, max(-maxDv, dv))
            var step = walkSpeedCur * CGFloat(dt)
            if abs(step) > dist { step = dx < 0 ? -dist : dist }   // never overshoot the target
            foot.x += step
            stepCarry += Double(abs(step) / max(1, unit) * 2)
            if stepCarry >= 1 {
                let n = Int(stepCarry)
                stepCarry -= Double(n)
                stats.bump(\.steps, by: n)
            }
            let ratio = abs(walkSpeedCur) / max(1, speed)
            // Deliberately slower pose cycling: at ~9-12 fps the legs blur
            // into a frantic flip-book. Five steps a second walking (seven
            // running) reads as a calm, weighty stride.
            let baseRate = running ? 7.0 : (trotting ? 6.0 : 5.2 * Double(speed / 70))
            let rate = max(2.0, baseRate * Double(ratio)) * paceNow
            walkPhase += dt * rate
            if running { sprite = Sprites.runFrame(walkPhase) }
            else if trotting { sprite = Sprites.trot[Int(walkPhase) % Sprites.trot.count] }
            else { sprite = Sprites.walk[Int(walkPhase) % 6] }
            lift = abs(CGFloat(sin(walkPhase * .pi))) * (running ? 3.5 : (trotting ? 2.6 : 1.5)) * ratio
            tilt = (running ? 5.5 : (trotting ? 3.5 : 2.2)) * ratio
            if dist < 1 {
                foot.x = targetX
                walkSpeedCur = 0
                triggerSquash(-0.045)
                strolling = false
                let next = then; then = nil
                if let next = next { next() } else { idle() }
            }
            // No mid-leg reaction stop: reactions happen when a leg ends
            // (via idle() above), so a run never freezes into a sit mid-stride.

        case .hop:
            hopT += dt
            let crouch = 0.16
            let p = hopT / hopDur
            if p < crouch {
                sprite = "hop_1"
                let c = CGFloat(p / crouch)
                poseSquash = -0.11 * sin(c * .pi * 0.5)
                tilt = -3.0 * c
            } else {
                if !hopTookOff {
                    hopTookOff = true
                    triggerSquash(0.13, vel: 0.4)
                }
                let q = CGFloat(min(1, (p - crouch) / (1 - crouch)))
                let arcFactor: CGFloat = hopTo.y > hopFrom.y ? 1 : 0.6
                // Let the arc peak reach the target window's height. (The
                // previous cap kept the peak a full Kiko-height below the
                // top of the visible screen, so jumps to high windows still
                // stopped at that old limited height.) The peak may now go
                // up to near the physical top of the screen, and if the
                // target is higher than that, the rise always grows enough
                // for her to actually reach the window top mid-jump.
                let dy = hopTo.y - hopFrom.y
                let desiredRise = max(unit * 0.55, dy + unit * 0.5)
                let apexBaseY = hopFrom.y + dy * 0.5
                let screenTopY = screen.frame.maxY - unit * 0.25
                let cappedRise = min(desiredRise,
                                     max(unit * 0.35, (screenTopY - apexBaseY) / arcFactor))
                let riseToReachTarget = max(0, (hopTo.y + unit * 0.2 - apexBaseY) / arcFactor)
                let rise = max(cappedRise, min(riseToReachTarget, desiredRise))
                // Ease the horizontal travel so take-off gathers speed and the
                // landing settles, instead of crossing at one constant rate.
                let eased = q * q * (3 - 2 * q)
                foot.x = hopFrom.x + (hopTo.x - hopFrom.x) * eased
                foot.y = hopFrom.y + (hopTo.y - hopFrom.y) * q + 4 * rise * q * (1 - q) * arcFactor
                let slope = (hopTo.y - hopFrom.y) + 4 * rise * (1 - 2 * q) * arcFactor
                tilt = max(-10, min(10, slope / max(1, unit) * 4.5))
                // Pick the pose from the vertical velocity: stretched going up,
                // tucked at the top, reaching down on the way back.
                sprite = slope > unit * 0.25 ? "hop_2" : (slope < -unit * 0.25 ? "hop_4" : "hop_3")
                if q >= 1 {
                    foot = hopTo
                    if hopLedge?.window != nil { stats.bump(\.windowVisits) }
                    if let l = hopLedge { ledge = l }
                    lostWindowChecks = 0
                    triggerSquash(-0.16, vel: -0.5)
                    let next = then; then = nil
                    act("hop_5", say: nil, for: 0.22) { if let next = next { next() } else { self.idle() } }
                }
            }

        case .fall:
            vy -= 2400 * CGFloat(dt)
            let top = foot.y
            foot.y += vy * CGFloat(dt)
            // Pose and lean follow the fall speed instead of staying frozen.
            sprite = vy > -350 ? "hop_3" : "hop_4"
            poseSquash = min(0.10, abs(vy) / 5000)
            tilt = -2 + max(-4, min(2, vy / 600))
            if let land = landing(x: foot.x, from: top, to: foot.y) {
                foot.y = land.y
                ledge = land
                lostWindowChecks = 0
                foot.x = min(max(foot.x, land.minX), land.maxX)
                let impact = min(0.20, max(0.08, abs(vy) / 3500))
                triggerSquash(-impact, vel: -0.7)
                // A fall landing leaves her dizzy, not relieved: wobble
                // through the dizzy frames before settling.
                actAnim(["dizzi_1", "dizzi_2"], rate: 1.6, say: "so dizzy… 😵‍💫", for: 2.2) { [weak self] in self?.idle() }
            }

        case .climb:
            // Advance the limb cycle by distance climbed, so the legs slow
            // down with her instead of cycling at one fixed rate.
            let climbStep = 55 * CGFloat(dt)
            climbPhase += Double(climbStep / max(1, unit * 0.14))
            let name = Sprites.climb[Int(climbPhase) % 4]
            sprite = name
            foot.y += climbStep
            // Each climbing frame draws the stalk at a slightly different x. Ease
            // between them instead of snapping, or she visibly shuffles sideways.
            foot.x += (climbX(name) - foot.x) * min(1, CGFloat(dt) * 10)
            tilt = CGFloat(sin(climbPhase * .pi)) * 2.0
            let top = bamboo.stalkTop - Sprites.get(name).units.height * unit * 0.85
            if foot.y >= top {
                foot.y = top
                let nap = forceBranch ?? Bool.random()
                forceBranch = nil
                if nap {
                    triggerSquash(-0.06)
                    enter(.branch, for: .random(in: 14...26), pose: "life_sleep_branch", say: "z z", then: nil)
                    foot.x = bamboo.stalkX - unit * 0.2
                    foot.y = bamboo.stalkTop - unit * 0.55
                } else {
                    act("climb_1", say: KikoMovement.chatter("the view up here! 🎋"), for: 1.3) { [weak self] in self?.startSlide() }
                }
            }

        case .branch:
            let branchBreath = breathing(rate: 1.1, depth: 0.04, liftAmp: 1.3)
            lift = branchBreath.lift
            poseSquash = branchBreath.squash
            if !sleptForIdle && expired { startSlide(say: "wheee!") }

        case .slide:
            sprite = "life_slide"
            foot.x += (climbX("life_slide") - foot.x) * min(1, CGFloat(dt) * 10)
            slideSpeed = min(330, slideSpeed + 520 * CGFloat(dt))
            foot.y -= slideSpeed * CGFloat(dt)
            tilt = -4.5
            poseSquash = min(0.07, slideSpeed / 4500)
            if foot.y <= ground.y {
                foot.y = ground.y
                ledge = ground
                foot.x = min(foot.x, ground.maxX)
                bambooTrip = false
                slideSpeed = 0
                triggerSquash(-0.15, vel: -0.5)
                act("hop_5", say: nil, for: 0.25) { [weak self] in self?.act("desk_wave", say: "again!", for: 1.6) { self?.idle() } }
            }

        case .peek:
            if !Sprites.peek.isEmpty {
                // ears and eyes first, then her head, a little wave, and a big smile
                let t = clock - peekStart, f = Sprites.peek
                sprite = t < 0.8 ? f[0] : t < 1.6 ? f[1] : t < 2.8 ? f[2] : f[3]
                if t > 1.6 && t < 2.8 && view.bubble == nil { view.bubble = KikoMovement.chatter("peekaboo!") }
            }
            poseSquash = CGFloat(sin(clock * 2.2)) * 0.015
            tilt = CGFloat(sin(clock * 2.0)) * 2.0
            let m = NSEvent.mouseLocation
            if hypot(m.x - foot.x, m.y - (foot.y + unit * 0.5)) < unit * 0.9 {
                act("life_startled", say: "eep!", for: 0.9) { [weak self] in
                    guard let self = self else { return }
                    self.walk(to: self.foot.x + self.unit * 5, run: true) { self.idle() }
                }
            } else if expired { finish() }

        case .peekOver:
            // behind the window's top edge: rises smoothly, peeks, waves, and ducks when the cursor comes close
            let t = clock - peekStart
            let m = NSEvent.mouseLocation
            let near = abs(m.x - foot.x) < unit * 0.7 && m.y > ledge.y - unit * 0.3 && m.y < ledge.y + unit * 0.8
            if t < 0.25 {
                foot.y = ledge.y
                clip = .zero                                   // still completely hidden
            } else {
                let wantPeek: CGFloat = (near || t < 1.3) ? 0.35 : 1.0
                peekSmooth += (wantPeek - peekSmooth) * min(1, CGFloat(dt) * 7.5)
                let drop = (1 - peekSmooth) * unit * 0.42
                foot.y = ledge.y - drop
                let edgeY = view.baseline + drop
                clip = NSRect(x: 0, y: edgeY, width: b.width, height: max(0, b.height - edgeY))
                if near || t < 1.35 {
                    sprite = peekSmooth < 0.55 ? "peek_new_0" : "peek_new_1"
                    if near { view.bubble = nil }
                } else {
                    let cycle = (t - 1.35).truncatingRemainder(dividingBy: 6)
                    if cycle > 4.4 {
                        sprite = "peek_new_2"
                        tilt = CGFloat(sin((cycle - 4.4) * 6)) * 3
                        if view.bubble == nil { view.bubble = ["hi!", "peekaboo!", "hehe"].randomElement()! }
                    } else {
                        sprite = cycle < 2.2 ? "peek_new_1" : "peek_new_3"
                        if cycle < 0.15 { view.bubble = nil }
                    }
                }
            }
            if expired && !near { finish() }

        case .ball:
            let a = area
            let r = Sprites.get(ballSprite).units.height * unit / 2
            ballV.dy -= 2400 * CGFloat(dt)
            var c = CGPoint(x: ballC.x + ballV.dx * CGFloat(dt), y: ballC.y + ballV.dy * CGFloat(dt))
            if c.x - r < a.minX { c.x = a.minX + r; ballV.dx = abs(ballV.dx) * 0.7; ballBounced() }
            if c.x + r > a.maxX { c.x = a.maxX - r; ballV.dx = -abs(ballV.dx) * 0.7; ballBounced() }
            if c.y + r > a.maxY { c.y = a.maxY - r; ballV.dy = -abs(ballV.dy) * 0.6; ballBounced() }
            var onFloor = false
            if c.y - r <= ground.y {
                c.y = ground.y + r
                if abs(ballV.dy) > 140 { ballV.dy = abs(ballV.dy) * 0.62; ballBounced() } else { ballV.dy = 0; onFloor = true }
                ballV.dx *= CGFloat(pow(0.3, dt))                      // rolling slows down on the floor
            }
            ballC = c
            ballRot -= ballV.dx * CGFloat(dt) / r * 180 / .pi           // spins as she rolls
            foot = CGPoint(x: c.x, y: c.y - r)
            sprite = ballSprite
            if onFloor && abs(ballV.dx) < 25 {
                if ballStill == 0 { ballStill = clock }
                if clock - ballStill > 0.7 { uncurl() }
            } else { ballStill = 0 }
            if mode == .ball && clock - ballStart > 7 { uncurl() }

        case .hang:
            foot.y = ledge.y
            let t = clock - hangStart
            if t < 2.3 {
                sprite = Int(t * 1.8) % 2 == 0 ? "hang_1" : "hang_2"
                tilt = CGFloat(sin(t * 7.5)) * 5.5
            } else {
                sprite = "hang_3"
                poseSquash = 0.05
            }
            if expired { finish() }

        case .tug:
            let rest = unit * 1.3
            let mth = mouth(pose)
            let strength: CGFloat = look == .charged ? 85 : (look == .low ? 50 : 65)
            tugGame.decay(dt)
            if !tugGrabbed {
                // waiting for you to grab the handle; the game starts on your first pull
                sprite = "tug_1"
                poseSquash = CGFloat(sin(clock * 3)) * 0.015
                if tugGame.dragging {
                    tugGrabbed = true
                    tugStartTime = clock
                    tugStartX = foot.x
                } else {
                    tugGame.handle = CGPoint(x: mth.x - rest, y: mth.y)
                    if clock - tugStartTime > 25 { tugGame.stop(); act("mood_hungry", say: "nobody wants to play? 🥺", for: 2.4) { [weak self] in self?.idle() } }
                }
            } else if tugGame.dragging {
                // holding still does nothing: only quick, hard yanks to the left move her
                let yank = max(0, tugGame.jerk - 380) * 0.6
                if yank > 0 { foot.x -= min(yank, 480) * CGFloat(dt) }
                foot.x += strength * CGFloat(dt)                                       // she pulls back all the time
                sprite = yank > 40 ? "tug_2" : "tug_1"
                tilt = yank > 40 ? -9.5 : -5.5
                if yank > 40 { shake = CGFloat(sin(clock * 45)) * 1.6 }
                if yank > 120 { view.bubble = ["grrr! 😤", "nnngh!", "never!"].randomElement()! }
                else if clock - tugStartTime > 2.5 && clock - tugStartTime < 3 && view.bubble == nil { view.bubble = "you have to YANK it! 😤" }
            } else {
                foot.x += strength * CGFloat(dt)                                       // you let go: she drags the stick away
                sprite = "tug_1"
                tilt = -4.5
                tugGame.handle = CGPoint(x: mth.x - rest, y: mth.y)
            }
            foot.x = min(max(foot.x, ground.minX), ground.maxX)
            pose = sprite
            if mode == .tug {
                tugGame.update(mouth: mouth(sprite), showHint: !tugGrabbed)
                if tugGrabbed {
                    let moved = foot.x - tugStartX
                    let timeUp = clock - tugStartTime > 30
                    if moved <= -unit * 3 || foot.x <= ground.minX + 1 || (timeUp && moved < 0) { tugOver(userWon: true) }
                    else if moved >= unit * 3 || (timeUp && moved >= 0) { tugOver(userWon: false) }
                }
            }

        case .game:
            // run after the lowest leaf, accelerating and braking like a chase
            if let tx = leafGame.target {
                let targetX = min(max(tx, ground.minX), ground.maxX)
                if abs(targetX - foot.x) > 4 || abs(chaseVelocity) > 18 {
                    let v = pursue(targetX, maxSpeed: 210, accel: 1300, dt: dt)
                    let ratio = abs(v) / 210
                    if v < -5 { facingLeft = true } else if v > 5 { facingLeft = false }
                    walkPhase += dt * (1.8 + 5.2 * Double(ratio)) * paceNow
                    sprite = Sprites.runFrame(walkPhase)
                    lift = abs(CGFloat(sin(walkPhase * .pi))) * 3.5 * ratio
                    tilt = 5.5 * ratio
                } else {
                    chaseVelocity = damp(chaseVelocity, 0, dt: dt, rate: 14)
                    sprite = "turn_front"
                }
                foot.x = min(max(foot.x, ground.minX), ground.maxX)
            } else { sprite = "turn_front"; chaseVelocity = 0 }
            if leafGame.step(dt, kikoX: foot.x) { view.bubble = "nom! " + leafGame.scoreText } else if Int(clock * 2) % 3 == 0 { view.bubble = leafGame.scoreText }

        case .hiding:
            // only the tip of her tail pokes out; it gives a tiny wiggle now and then
            let since = clock - nextWiggle
            if since > 0 && since < 0.9 { lift = CGFloat(sin(since * 20)) * 3 }
            if since > 0.9 { nextWiggle = clock + .random(in: 12...18) }
            let edge = hideEdgeX - (foot.x - W / 2)
            clip = hideFlip ? NSRect(x: 0, y: 0, width: max(0, edge), height: b.height) : NSRect(x: edge, y: 0, width: max(0, b.width - edge), height: b.height)
            if clock - hideStarted > 100 { foundKiko(byUser: false) }

        case .sleep:
            // Now and then an ear twitches in her sleep.
            if pose == "sw_3" {
                if clock >= nextEarTwitchAt {
                    earTwitchUntil = clock + 0.7
                    nextEarTwitchAt = clock + .random(in: 6...11)
                }
                if clock < earTwitchUntil { sprite = "sw_4" }
            }
            if clock >= nextSnoreAt, pose == "sw_3" || pose == "life_curl" {
                nextSnoreAt = clock + .random(in: 10...18)
                noise(.snore, volume: 0.55)
            }
            let sleepBreath = breathing(rate: 1.1, depth: 0.04, liftAmp: 1.3)
            lift = sleepBreath.lift
            poseSquash = sleepBreath.squash
            if !sleptForIdle && expired { finish() }

        case .act:
            if !anim.isEmpty {
                let i = Int((clock - actStart) * animRate)
                sprite = anim[animOnce ? min(anim.count - 1, i) : i % anim.count]
            }
            if pose == "desk_sit", anim.isEmpty {
                // Sitting acts (e.g. tired lines) use the idle sequencer too.
                sprite = idleSequenceSprite()
            }
            if spinning { facingLeft = Int((clock - actStart) * 1.6 * paceNow) % 2 == 0 }
            if pose == "play_back" {
                lift = abs(CGFloat(sin(clock * 4.5))) * 3
                tilt = CGFloat(sin(clock * 4.2)) * 6
            }
            if pose == "life_eat" {
                poseSquash = -0.025 * abs(CGFloat(sin(clock * 4.5)))
                tilt = CGFloat(sin(clock * 2.8)) * 2.0
            }
            if pose == "yawn_1" {
                poseSquash = CGFloat(sin(min(1, (clock - actStart) / 2.0) * .pi)) * 0.045
            }
            if pose == "purr_1" {
                poseSquash = CGFloat(sin(clock * 3)) * 0.008       // the frames carry the purr; just a hint of breath
            }
            if pose == "dizzi_1" {
                // Swaying unsteadily while the dizzy frames alternate.
                let wobble = clock - actStart
                tilt = CGFloat(sin(wobble * 3.2)) * 2.0
                poseSquash = CGFloat(sin(wobble * 3.2)) * 0.01
            }
            if expired { finish() }

        case .dance:
            // Looping dance sheet: 0 sway-left, 1 center bounce,
            // 2 sway-right, 3 hop — one frame per beat.
            let beat = clock * 1.55 * paceNow
            let step = Int(beat)
            let frame = step % 4
            if !Sprites.danceMoves.isEmpty {
                // 12 different moves, a new one every 8 beats.
                sprite = Sprites.danceFrame(beat: step)
                let move = Sprites.danceMove(beat: step) ?? ""
                if step / 8 != dancePatternBar {
                    dancePatternBar = step / 8
                    // Travelling moves head for the side with more room.
                    danceTravelLeft = foot.x > (area.minX + area.maxX) / 2
                }
                if move == "moonwalk" || move == "conga" {
                    // Moonwalk glides backwards; the conga hops forwards. Turn around at the edges.
                    let speed = unit * (move == "conga" ? 0.55 : 0.4) * CGFloat(paceNow)
                    if foot.x < area.minX + unit * 0.7 { danceTravelLeft = false }
                    if foot.x > area.maxX - unit * 0.7 { danceTravelLeft = true }
                    foot.x += (danceTravelLeft ? -1 : 1) * speed * CGFloat(dt)
                    // The art faces right: the conga faces where she goes, the moonwalk faces away.
                    facingLeft = move == "conga" ? danceTravelLeft : !danceTravelLeft
                } else {
                    facingLeft = (step / 8) % 2 == 1
                }
            } else {
                // A new little routine every 8 beats, so the dance doesn't loop like a GIF.
                if step / 8 != dancePatternBar {
                    dancePatternBar = step / 8
                    let routines: [[Int]] = [[0, 1, 2, 1], [0, 1, 2, 3], [2, 1, 0, 1], [0, 0, 2, 2], [1, 3, 1, 3], [0, 1, 2, 3]]
                    dancePattern = routines.filter { $0 != dancePattern }.randomElement() ?? [0, 1, 2, 3]
                }
                sprite = "dance_\(dancePattern[step % 4])"
            }
            if Sprites.danceMoves.isEmpty {
                tilt = CGFloat(cos(beat * .pi / 2)) * 4
                facingLeft = (step / 8) % 2 == 1
                lift = abs(CGFloat(sin(beat * .pi))) * unit * 0.055 + (frame == 3 ? unit * 0.06 : 0)
            } else {
                // The moves carry the motion; just a light bounce on the beat (none mid-breakdance).
                let move = Sprites.danceMove(beat: step) ?? ""
                tilt = move == "breakdance" ? 0 : CGFloat(cos(beat * .pi / 2)) * 1.5
                lift = move == "breakdance" ? 0 : abs(CGFloat(sin(beat * .pi))) * unit * 0.03
            }
            poseSquash = CGFloat(sin(beat * 2 * .pi)) * 0.025
            if clock > until { view.bubble = nil }
            stats.joy += dt * 0.08; stats.clamp()
            emit(.note, 2.0, dt)
            if clock - danceStartedAt > 150 {
                endDance(say: "phew! too much dancing 😅", snooze: true)
            }

        case .laser:
            if !laserGame.running { idle(); break }
            laserGame.step(dt, kikoX: foot.x)
            if laserGame.finished {
                stopLaser(say: ["where did it go? 🥺", "aww…", "come back, laser!"].randomElement()!)
                break
            }
            let dot = laserGame.screenPoint
            let targetX = min(max(dot.x, ledge.minX), ledge.maxX)
            let dx = targetX - foot.x
            let adx = abs(dx)
            if adx > unit * 0.22 || abs(chaseVelocity) > 20 {
                let v = pursue(targetX, maxSpeed: 245, accel: 1500, dt: dt)
                let ratio = abs(v) / 245
                if v < -5 { facingLeft = true } else if v > 5 { facingLeft = false }
                walkPhase += dt * (1.8 + 6.2 * Double(ratio)) * paceNow
                sprite = Sprites.runFrame(walkPhase)
                lift = abs(CGFloat(sin(walkPhase * .pi))) * 3.4 * ratio
                tilt = 6 * ratio
            } else {
                chaseVelocity = damp(chaseVelocity, 0, dt: dt, rate: 14)
                facingLeft = dot.x < foot.x
                sprite = "play_up"
                let bounce = abs(CGFloat(sin(clock * 7)))
                lift = bounce * unit * 0.055
                poseSquash = -0.02 + bounce * 0.035
                tilt = dx < 0 ? 4.5 : -4.5
            }
            if laserGame.catchIfTouching(CGPoint(x: foot.x, y: foot.y + unit * 0.55)) {
                stats.bump(\.laserCatches)
                stats.joy += 4; stats.clamp()
                burst(.sparkle, 5)
                triggerSquash(0.09)
                view.bubble = ["gotcha! ✨", "ha! 🔴", "caught it!"].randomElement()!
                laserBubbleUntil = clock + 1.1
            } else if clock > laserBubbleUntil, view.bubble != nil {
                view.bubble = nil
            }
            foot.x = min(max(foot.x, ledge.minX), ledge.maxX)

        case .butterfly:
            if !butterflyGame.running { idle(); break }
            butterflyGame.step(dt, kiko: foot)
            if butterflyGame.finished {
                stopButterfly(say: ["where did it go? 🦋", "it fluttered away…", "come back, butterfly!"].randomElement()!)
                break
            }
            let fly = butterflyGame.screenPoint
            let targetX = min(max(fly.x, ledge.minX), ledge.maxX)
            let dx = targetX - foot.x
            let adx = abs(dx)
            let above = fly.y - foot.y
            if adx > unit * 0.30 || (abs(chaseVelocity) > 20 && above <= unit * 0.95) {
                // Stalk: pad along the ledge under the butterfly.
                let v = pursue(targetX, maxSpeed: 250, accel: 1500, dt: dt)
                let ratio = abs(v) / 250
                if v < -5 { facingLeft = true } else if v > 5 { facingLeft = false }
                walkPhase += dt * (1.8 + 6.2 * Double(ratio)) * paceNow
                sprite = Sprites.runFrame(walkPhase)
                lift = abs(CGFloat(sin(walkPhase * .pi))) * 3.4 * ratio
                tilt = 6 * ratio
                if adx < unit * 0.9 {
                    // Creeping closer: crouch a little like a cat about to pounce.
                    poseSquash -= 0.03
                    tilt += 2.5
                }
            } else {
                chaseVelocity = damp(chaseVelocity, 0, dt: dt, rate: 14)
                facingLeft = fly.x < foot.x
                if above > unit * 0.95, clock >= nextPounceAt {
                    // Pounce! She hops for it; the butterfly darts away.
                    nextPounceAt = clock + 2.4
                    butterflyGame.pounceMiss(kikoX: foot.x)
                    hop(to: CGPoint(x: targetX, y: ledge.y), landing: ledge) { [weak self] in
                        self?.mode = .butterfly
                    }
                    break
                }
                // Low butterfly: watch it with happy little bounces.
                sprite = "play_up"
                let bounce = abs(CGFloat(sin(clock * 5)))
                lift = bounce * unit * 0.045
                poseSquash = -0.015 + bounce * 0.03
                tilt = dx < 0 ? 4 : -4
            }
            if butterflyGame.catchIfTouching(CGPoint(x: foot.x, y: foot.y + unit * 0.6)) {
                stats.bump(\.butterflyCatches)
                stats.joy += 5; stats.clamp()
                burst(.sparkle, 6)
                triggerSquash(0.09)
                view.bubble = ["gotcha! 🦋", "so pretty! ✨", "caught it!"].randomElement()!
                butterflyBubbleUntil = clock + 1.4
            } else if clock > butterflyBubbleUntil, view.bubble != nil {
                view.bubble = nil
            }
            foot.x = min(max(foot.x, ledge.minX), ledge.maxX)

        case .typing:
            if clock - lastTypingAt > 2.5 {
                idle()
                break
            }
            keyTimes.removeAll { $0 < clock - 1.2 }
            if clock - typingEnteredAt < 0.5 {
                sprite = "typing_0"   // ready/hover, paws poised
            } else if keyTimes.count >= 8 {
                sprite = "typing_3"   // deep focus: rapid typing
            } else {
                sprite = ["typing_1", "typing_2", "typing_3", "typing_2"][typingStep % 4]
            }
            lift = CGFloat(sin(clock * 7 * paceNow)) * 0.7
            tilt = CGFloat(sin(clock * 5 * paceNow)) * 1.5
            stats.joy += dt * 0.02; stats.clamp()

        case .held:
            // Surprised, then kicking while you move her, then dangling calmly when still.
            if Sprites.has("held_1") {
                let t = clock - heldSince
                if t < 0.45 { sprite = "held_1" }
                else if clock - lastDragAt < 0.5 { sprite = Int(clock * 5 * paceNow) % 2 == 0 ? "held_2" : "held_3" }
                else if clock - lastDragAt < 1.4 { sprite = "held_1" }
                else { sprite = "held_4" }
                tilt = CGFloat(sin(clock * 3.2)) * 2.5        // a gentle sway from the scruff
            }

        case .hidden:
            break
        }

        if snapFadeStart >= 0 {
            let p = (clock - snapFadeStart) / 0.3
            if quiet || meetingHidden || mode == .hidden { snapFadeStart = -1 }
            else if p >= 1 { window.alphaValue = 1; snapFadeStart = -1 }
            else { window.alphaValue = 0.15 + 0.85 * CGFloat(p) }
        }

        let spr = Sprites.get(sprite)
        view.sprite = spr
        view.clipRect = clip
        let apple = sprite == "life_eat_empty"
        if apple != holdingApple {
            holdingApple = apple
            view.held = apple ? (Sprites.get("prop_apple"), 0.26, spr.hold ?? CGPoint(x: 0.4, y: 0.5)) : nil
        }
        view.facingLeft = mode == .hiding ? hideFlip : (facingLeft && mode != .ball && mode != .climb && mode != .slide && mode != .branch && mode != .peek && mode != .peekOver && mode != .hang && mode != .tug)
        // Ease lift/tilt/shake toward this frame's targets so mode changes
        // don't snap her posture; rates are frame-rate independent.
        // Reduce motion (Settings or macOS Accessibility) tones down the added wobble.
        smoothLift = damp(smoothLift, lift * motionScale, dt: dt, rate: 24)
        smoothTilt = damp(smoothTilt, tilt * motionScale, dt: dt, rate: 13)
        smoothShake = damp(smoothShake, shake * motionScale, dt: dt, rate: 30)
        view.lift = smoothLift
        view.shake = smoothShake
        view.rotation = mode == .ball ? ballRot : 0
        if mode == .ball || mode == .hiding {
            view.scaleX = 1; view.scaleY = 1; view.tilt = 0
        } else {
            let sy = max(0.75, min(1.25, 1 + (squash + poseSquash) * motionScale))
            view.scaleY = sy
            view.scaleX = 1 / sqrt(sy)
            view.tilt = smoothTilt
        }
        if mode != .game && mode != .laser && mode != .butterfly && mode != .typing { chaseVelocity = 0 }
        let grounded = ledge.window == nil && [.idle, .walk, .act, .dance, .game, .laser, .butterfly, .typing].contains(mode)
        view.contactShadow = grounded ? 1 : 0
        // On a high window her head would hide behind the menu bar; lift her
        // window above it while she's up there (or jumping up there), then
        // drop back down after.
        let activeLedge = mode == .hop ? hopLedge : ledge
        let onHighWindow = activeLedge?.window != nil && (activeLedge?.y ?? 0) > area.maxY - unit * 1.2
        let desiredLevel = NSWindow.Level(rawValue: onHighWindow ? NSWindow.Level.statusBar.rawValue + 1 : NSWindow.Level.floating.rawValue + 1)
        if window.level != desiredLevel { window.level = desiredLevel }
        view.look = mode == .hiding ? .normal : look
        view.glow = look == .charged && mode != .hiding ? CGFloat(0.55 + 0.45 * sin(clock * 3)) : 0
        bamboo.setVisible(bambooTrip || mode == .climb || mode == .branch || mode == .slide || clock < bambooShowUntil)
        if mode != .hiding { ambience(dt) } else if !particles.isEmpty { particles = []; view.particles = [] }
        if mode != .held { place() }
        updateClickThrough()
    }

    /// While Kiko is on a window, she rides along when it moves. Only if it's gone (closed, minimised,
    /// another Space) for a few checks in a row does she fall.
    private func rideWindow() {
        guard let id = ledge.window, mode != .held, mode != .hop, mode != .fall, mode != .hidden, mode != .hiding else { return }
        guard let r = currentRect(of: id) else {
            lostWindowChecks += 1
            if lostWindowChecks >= 4 {
                lostWindowChecks = 0
                if mode == .peekOver { foot.y = ledge.y }
                ledge = ground
                fall(say: "whoa!")
            }
            return
        }
        lostWindowChecks = 0
        let dx = r.minX - ledge.leftX, dy = r.maxY - ledge.y
        if abs(dx) > 0.5 || abs(dy) > 0.5 {
            foot.x += dx; foot.y += dy
            if mode == .walk { targetX += dx }
            ledge = Ledge(window: id, minX: r.minX + unit * 0.5, maxX: r.maxX - unit * 0.5, y: r.maxY, leftX: r.minX)
            foot.x = min(max(foot.x, ledge.minX), ledge.maxX)
            if hypot(dx, dy) > 8 && mode == .idle { triggerSquash(-0.04) }
            if hypot(dx, dy) > 25, mode == .idle || mode == .walk {
                view.bubble = ["wheee!", "whoa!"].randomElement()!
                until = max(until, clock + 1.2)
            }
        }
    }

    /// Twice a second: power, reminders, agent inbox, weather and away detection.
    private func slowChecks() {
        motionScale = KikoMovement.reduceMotion ? 0.3 : 1
        calendarChecks()
        // In full screen, notch Kiko sometimes gets bored and does a little work.
        if quiet && notch.isVisible && Double.random(in: 0..<1) < 1.0 / 90 { startWorking() }
        if KikoNotch.mode == .always && !quiet { syncNotch() }   // follows display changes
        // reminders
        for r in Reminders.takeDue() {
            NSSound(named: NSSound.Name("Glass"))?.play()
            deliver("⏰ " + r.text, urgent: true, seconds: 25)
        }

        let agentEvents = AgentConnect.poll(), inboxEvents = AgentInbox.poll()
        if KikoUpdates.agentAlerts {
            for e in agentEvents {
                incoming(NewsItem(source: e.agent.rawValue, detail: e.project, text: e.text, short: e.text,
                                  needsYou: e.needsYou, fromAgent: true))
            }
            for e in inboxEvents {
                incoming(NewsItem(source: "Agent", detail: nil, text: e.message, short: e.message,
                                  needsYou: e.kind == "needs", fromAgent: true))
            }
        }
        flushNews()
        weather.refreshIfNeeded()
        if quiet || meetingHidden || mode == .hidden { return }

        // The ground moved (Dock shown or hidden, display changes): hop up onto it or drop down.
        if ledge.window == nil, mode == .idle || mode == .walk {
            let g = ground
            if abs(g.y - foot.y) > 2 { bamboo.layout(area: area, unit: unit, growth: stats.bamboo) }   // her stalk moves too
            if g.y > foot.y + 2 {
                ledge = g
                let x = min(max(foot.x, g.minX), g.maxX)
                hop(to: CGPoint(x: x, y: g.y), landing: g) { [weak self] in
                    self?.act("desk_wave", say: KikoMovement.chatter("hop! up on the Dock"), for: 1.4) { self?.idle() }
                }
            } else if g.y < foot.y - 2 {
                ledge = g
                fall(say: nil)
            } else if abs(ledge.y - g.y) > 0.5 || abs(ledge.maxX - g.maxX) > 0.5 {
                ledge = g
            }
        }

        // charging and battery
        let p = PowerState.read()
        if p != power {
            let was = power.look
            let oldPower = power
            power = p
            if p.look == .charged && was != .charged { chargeStartedAt = clock }
            if KikoNotch.alertPower && notch.isVisible {
                if p.charging && !oldPower.charging {
                    notch.post("⚡ charging · \(p.percent)%", seconds: 3.5); notch.react(.hop)
                } else if p.look == .low && was != .low {
                    notch.post("🪫 \(p.percent)% battery left", seconds: 5); notch.react(.startled)
                } else if p.plugged && p.percent >= 100 && oldPower.percent < 100 {
                    notch.post("🔋 fully charged", seconds: 3.5); notch.react(.wave)
                }
            }
            if p.look == .charged && was != .charged && KikoPrefs.chargeEffect && [.idle, .act, .walk, .peek].contains(mode) {
                burst(.zap, 8); burst(.sparkle, 10)
                act("shock", say: "zap! ⚡ charging up!", for: 1.8) { [weak self] in self?.idle() }
            } else if p.look == .low && was != .low && [.idle, .act, .walk].contains(mode) {
                act("desk_sit", say: "running low on energy… 🪫 \(p.percent)%", for: 3) { [weak self] in self?.idle() }
            } else if was == .charged && p.look == .normal && p.plugged && [.idle, .act].contains(mode) {
                act("desk_wave", say: "all charged up! 🔋", for: 2) { [weak self] in self?.idle() }
            }
        }

        let anyInput = CGEventType(rawValue: ~0)!
        let idleSecs = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        // Back at the Mac after a while: sum up what came in meanwhile.
        if idleSecs > 120 { wasAway = true } else if wasAway && idleSecs < 2 {
            wasAway = false
            if !KikoNews.shared.unread.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in self?.recapNow(spoken: KikoUpdates.readAloud) }
            }
        }
        let busy: Set<Mode> = [.sleep, .branch, .held, .hop, .fall, .climb, .slide, .peekOver, .hidden, .game, .hiding, .hang, .tug, .ball, .dance, .laser, .butterfly, .typing]
        if idleSecs > 180, !busy.contains(mode) {
            nap()
            sleptForIdle = true
        } else if sleptForIdle, mode == .sleep || mode == .branch, idleSecs < 1.5 {
            sleptForIdle = false
            if mode == .branch { startSlide(say: "! you're back!"); return }
            act("shock", say: "! you're back!", for: 1.4) { [weak self] in
                self?.act("desk_wave", say: "missed you ♥", for: 2.2) { self?.idle() }
            }
        }
    }

    /// Fullscreen apps and presentations: Kiko gets off the screen instantly.
    private func checkFullscreen() {
        // A full-screen window must stay up for 0.4 s before she goes quiet: during a desktop
        // swipe the window list can briefly show a screen-sized window that isn't really there.
        let now = CACurrentMediaTime()
        var fs = fullscreenShowing() && clock > quietOverrideUntil
        if fs {
            if fullscreenSeenAt == nil { fullscreenSeenAt = now }
            fullscreenGoneAt = nil
            if !quiet, now - (fullscreenSeenAt ?? now) < 0.4 { fs = false }
        } else {
            fullscreenSeenAt = nil
            if quiet {
                if fullscreenGoneAt == nil { fullscreenGoneAt = now }
                // Only back to the desktop once no full-screen app has been showing for a moment.
                if now - (fullscreenGoneAt ?? now) < 0.9 { fs = true }
            }
        }
        if fs && !quiet {
            quiet = true
            applyVisibility(animated: false)
            syncNotch()
        } else if !fs && quiet {
            unquiet()
        }
        // Self-heal: she should be visible but the window somehow got stuck
        // invisible (dropped animation / Space-transition race). Force her
        // back after a grace second past unquiet; skipped during acts so a
        // manual hide fade is never fought.
        if !quiet && !meetingHidden && mode != .hidden && mode != .act,
           Date().timeIntervalSince(lastUnquietAt) > 1,
           now - lastHealAt > 1,
           window.alphaValue < 0.99 || view.isHidden || !window.isVisible || now - lastFrameWall > 0.6 {
            lastHealAt = now
            NowPlaying.log("self-heal: alpha=\(window.alphaValue) hidden=\(view.isHidden) visible=\(window.isVisible) stalled=\(now - lastFrameWall)")
            window.alphaValue = 1
            view.isHidden = false
            window.orderFrontRegardless()
            last = CACurrentMediaTime()
            frames.start(for: view) { [weak self] now in self?.tick(at: now) }
        }
    }

    /// After a desktop swipe: put her window back in front on the new desktop and restart her frame clock.
    private func reassertAfterSpaceChange() {
        checkFullscreen()
        if quiet { syncNotch(); return }          // another full-screen app: make sure the notch is up front
        guard !meetingHidden, mode != .hidden else { return }
        if let wid = ledge.window, currentRect(of: wid) == nil { ledge = ground; foot.y = ledge.y }
        window.alphaValue = 1
        view.isHidden = false
        place()
        window.orderFrontRegardless()
        last = CACurrentMediaTime()
        frames.start(for: view) { [weak self] now in self?.tick(at: now) }
    }

    private func unquiet() {
        guard quiet else { return }
        quiet = false
        lastUnquietAt = Date()
        syncNotch()
        applyVisibility()
    }

    /// Keeps the notch around exactly while a fullscreen app owns Kiko's screen.
    /// Shows the notch island per Settings → Notch: in full-screen apps, or always.
    /// In always-on mode it sits flush with the hardware notch while desktop Kiko is out,
    /// and mini Kiko moves in when desktop Kiko is hidden or a full-screen app is up.
    private func syncNotch() {
        let m = KikoNotch.mode
        if m == .off || !notchLounge { notch.hide(); return }
        if quiet {
            notch.setCollapsedIdle(false)
            notch.show(on: screen)
        } else if m == .always, let s = NSScreen.kikoNotchScreen {
            notch.setCollapsedIdle(mode != .hidden)
            notch.show(on: s)
        } else {
            notch.hide()
        }
    }

    /// Refreshes the next event each minute and gives a heads-up 5 minutes before it starts.
    private func calendarChecks() {
        guard KikoNotch.calendar, KikoCalendar.authorized else { return }
        if clock - lastCalendarRefresh > 60 { lastCalendarRefresh = clock; calendar.refresh() }
        guard let e = calendar.next, !remindedEvents.contains(e.id) else { return }
        let secs = e.start.timeIntervalSinceNow
        guard secs > 0, secs <= 300 else { return }
        remindedEvents.insert(e.id)
        let mins = max(1, Int((secs / 60).rounded(.up)))
        if notch.isVisible {
            notch.post("📅 \(e.title) in \(mins) min", seconds: 10)
            notch.react(.wave)
        } else {
            deliver("📅 \(e.title) in \(mins) min", urgent: false, seconds: 8)
        }
    }

    /// Weather, battery and calendar state for the notch card's tiles.
    private func notchInfo() -> NotchBar.Info {
        var info = NotchBar.Info()
        if let t = weather.tempC {
            let icon: String
            switch weather.sky {
            case .clear?: icon = weather.isDay ? "☀️" : "🌙"
            case .clouds?: icon = "☁️"
            case .fog?: icon = "🌫️"
            case .rain?: icon = "🌧️"
            case .snow?: icon = "❄️"
            case .storm?: icon = "⛈️"
            case nil: icon = "🌡️"
            }
            info.weather = "\(icon) \(Int(t.rounded()))°"
            info.place = weather.city
        }
        if power.hasBattery { info.battery = "\(power.charging ? "⚡" : "🔋") \(power.percent)%" }
        info.calendarOn = KikoNotch.calendar && KikoCalendar.authorized
        return info
    }

    /// Applies Settings → Notch: visibility, hover, and starts or stops the live data.
    func applyNotchSettings() {
        notchLounge = KikoNotch.mode != .off
        notch.setHoverToOpen(KikoNotch.hoverToOpen)
        if KikoNotch.nowPlaying { nowPlaying.start() } else { nowPlaying.stop(); notch.setTrack(nil) }
        if KikoNotch.calendar && KikoCalendar.authorized { calendar.start() } else { calendar.stop(); notch.setNextEvent(nil) }
        systemEvents.setBluetooth(KikoNotch.alertBluetooth)
        systemEvents.setNetwork(KikoNotch.alertNetwork)
        syncNotch()
    }

    /// A short system notice: in the notch when it's showing, otherwise from desktop Kiko.
    private func systemNotice(_ text: String, reaction: NotchBar.Reaction, seconds: Double = 4) {
        if notch.isVisible {
            notch.post(text, seconds: seconds)
            notch.react(reaction)
        } else if !quiet, [.idle, .act, .walk].contains(mode) {
            let pose = reaction == .startled ? "life_startled" : "desk_wave"
            act(pose, say: text, for: min(seconds, 3.5)) { [weak self] in self?.idle() }
        }
    }

    private var lastNoticeAt: [String: Double] = [:]

    private func systemEvent(_ e: SystemEvents.Event) {
        // One notice per device or network change per 30 s; Bluetooth devices often
        // report the same connection several times in a row.
        let key: String
        switch e {
        case .bluetoothConnected(let n, _): key = "bt+" + n
        case .bluetoothDisconnected(let n, _): key = "bt-" + n
        case .offline: key = "net-"
        case .online: key = "net+"
        }
        if clock - (lastNoticeAt[key] ?? -1000) < 30 { return }
        lastNoticeAt[key] = clock
        switch e {
        case .bluetoothConnected(let name, let headphones):
            systemNotice(headphones ? "🎧 \(name) connected" : "✨ \(name) connected", reaction: headphones ? .dance : .wave, seconds: 3.5)
        case .bluetoothDisconnected(let name, let headphones):
            systemNotice(headphones ? "🎧 \(name) disconnected" : "\(name) disconnected", reaction: .wave, seconds: 3)
        case .offline:
            systemNotice("uh oh, the internet's gone 📡", reaction: .startled)
        case .online:
            systemNotice("back online! ✨", reaction: .hop, seconds: 3)
        }
    }

    /// Shows or hides her window for fullscreen apps and calls. Manually hiding
    /// (`mode == .hidden`) always wins over fading back in.
    private func applyVisibility(animated: Bool = true) {
        if quiet || meetingHidden {
            window.alphaValue = 0                 // hard cut: no fade to notice
            view.isHidden = true                  // don't keep drawing a window nobody can see
            bamboo.setVisible(false)
            window.ignoresMouseEvents = true
            if leafGame.running { leafGame.stop() }
            if tugGame.running { tugGame.stop() }
            if laserGame.running { laserGame.stop() }
            if butterflyGame.running { butterflyGame.stop() }
            if mode != .hidden && mode != .held { view.bubble = nil }
        } else {
            view.isHidden = false
            if mode != .hidden {
                // Re-validate her spot: the ledge window may have closed (or
                // displays rearranged) while she was away in fullscreen.
                if let wid = ledge.window, currentRect(of: wid) == nil {
                    ledge = ground
                    foot.y = ledge.y
                }
                let vis = area
                foot.x = min(max(foot.x, vis.minX + unit * 0.4), max(vis.minX + unit * 0.4, vis.maxX - unit * 0.4))
                foot.y = min(max(foot.y, vis.minY), vis.maxY)
                place()
                // Direct alpha restore (no animator): an alpha animation
                // started as the fullscreen Space deactivates can be dropped
                // by the window server, leaving her stuck invisible at
                // alpha 0 after coming back. Setting the value directly and
                // re-fronting the window always brings her back.
                window.alphaValue = 1
                window.orderFrontRegardless()
                last = CACurrentMediaTime()
                frames.start(for: view) { [weak self] now in self?.tick(at: now) }
            }
        }
    }

    private func updateClickThrough() {
        if view.isDragging { window.ignoresMouseEvents = false; return }
        let p = view.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        let hit = view.hits(p)
        checkStroke(over: hit)
        if window.ignoresMouseEvents == hit { window.ignoresMouseEvents = !hit }
    }

}
