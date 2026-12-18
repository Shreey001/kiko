import AppKit

//  Spring motion, hover-to-open and the Now Playing / calendar / timer card are
//  adapted from ideas and values in DynamicNotch and boring.notch (GPL-3.0, see THIRD_PARTY_NOTICES).

/// A small black island at the top of the screen: in full-screen apps, or always (Settings → Notch).
/// A miniature Kiko sits inside it, looks around, waves, nibbles snacks,
/// hides, naps and dances to music. Alert cards unfold from the island when
/// something happens.
final class NotchBar {
    private struct Note {
        let text: String
        let seconds: Double
        let urgent: Bool
    }

    private static let panelSize = NSSize(width: 560, height: 230)

    private let panel: NSPanel
    private let notchView: NotchView
    private let frames = FrameDriver()
    private var outsideClickMonitors: [Any] = []
    private var current: Note?
    private var until: CFTimeInterval = 0
    private var queue: [Note] = []

    private var music = false
    private var meeting = false
    private var callBehavior: CallBehavior = .quiet

    // Focus timer (25 min by default, or a preset), shown as a ring in the island while active.
    private var focusTotal: Double = 25 * 60
    private var focusPausedRemaining: Double = 25 * 60
    private var focusEndsAt: CFTimeInterval?
    private var focusRunning = false

    var isFocusRunning: Bool { focusRunning }
    var focusRemaining: Double {
        if focusRunning, let end = focusEndsAt { return max(0, end - CACurrentMediaTime()) }
        return focusPausedRemaining
    }
    var focusTotalSeconds: Double { focusTotal }

    /// Called when mini Kiko starts nibbling, so the real stats can count it.
    var onSnack: (() -> Void)?

    /// Live stats for the clicked notch card (bigger Kiko + feed buttons).
    var statsProvider: (() -> Stats)?
    /// Called when Apple/Bamboo is tapped in the clicked notch card.
    var onFeed: ((Food.Kind) -> Void)?

    private(set) var isVisible = false

    init() {
        notchView = NotchView(frame: NSRect(origin: .zero, size: NotchBar.panelSize))
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: NotchBar.panelSize),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.contentView = notchView
        notchView.onSnack = { [weak self] in self?.onSnack?() }
        notchView.statsProvider = { [weak self] in self?.statsProvider?() ?? Stats() }
        notchView.onFeed = { [weak self] kind in self?.onFeed?(kind) }
        notchView.focusProvider = { [weak self] in
            guard let self else { return (25 * 60, 25 * 60, false) }
            return (self.focusRemaining, self.focusTotal, self.focusRunning)
        }
        notchView.onToggleFocus = { [weak self] in self?.toggleFocus() }
        notchView.onMusicControl = { [weak self] action in self?.musicControl(action) }
        notchView.onTimer = { [weak self] minutes in self?.startTimer(minutes: minutes) }
        notchView.onTimerControl = { [weak self] action in
            guard let self = self else { return }
            switch action {
            case "toggle": self.toggleFocus()
            case "stop": self.stopTimer()
            default: self.addToTimer(minutes: 5)
            }
        }
    }

    /// Now Playing source; when set, music buttons use it (works for every app, browsers too).
    var nowPlaying: NowPlaying?

    /// Always-on mode: while desktop Kiko is out, the island sits flush with the hardware
    /// notch and only grows for music, timers, events, alerts or when you hover it.
    func setCollapsedIdle(_ on: Bool) { notchView.collapsedIdle = on }
    func setHoverToOpen(_ on: Bool) { notchView.hoverToOpen = on }
    func setTrack(_ t: NowPlaying.Track?) { notchView.setTrack(t) }
    func setNextEvent(_ e: KikoCalendar.Event?) { notchView.nextEvent = e }

    /// Weather, battery and calendar state for the card's tiles.
    struct Info {
        var weather: String?      // "☀️ 12°"
        var place: String?        // "London"
        var battery: String?      // "⚡ 82%"
        var calendarOn = false
    }
    var infoProvider: (() -> Info)? {
        get { notchView.infoProvider }
        set { notchView.infoProvider = newValue }
    }
    /// Opens Kiko's Settings on a tab ("notch", "effects").
    var onOpenSettings: ((String) -> Void)? {
        get { notchView.onOpenSettings }
        set { notchView.onOpenSettings = newValue }
    }

    /// Called when the card's dance button is pressed (true = start, false = stop).
    var onDance: ((Bool) -> Void)? {
        get { notchView.onDance }
        set { notchView.onDance = newValue }
    }
    /// Notch Kiko dances (or stops) without music, in step with desktop Kiko.
    func setDancing(_ on: Bool, seconds: Double = 30) { notchView.setManualDance(on, seconds: seconds) }

    /// Mini Kiko's reaction to a system alert.
    enum Reaction { case hop, wave, startled, dance }
    func react(_ r: Reaction) { notchView.react(r) }

    /// Starts a timer of this many minutes (replaces any running one).
    func startTimer(minutes: Double) {
        focusTotal = minutes * 60
        focusPausedRemaining = focusTotal
        focusEndsAt = CACurrentMediaTime() + focusTotal
        focusRunning = true
    }

    /// Keeps mini Kiko in step with the real music, mic and camera.
    func setAmbient(music: Bool, meeting: Bool, behavior: CallBehavior) {
        self.music = music
        self.meeting = meeting
        callBehavior = behavior
        // Only drive the view while it is up; when it appears, `show` applies
        // the latest ambient state, so no stale bubbles flash onscreen.
        guard isVisible else { return }
        notchView.setAmbient(music: music, meeting: meeting, behavior: behavior)
    }

    /// Places the island at the top centre of this screen. It stays put for
    /// the whole fullscreen session; only the card unfolds when something happens.
    func show(on screen: NSScreen) {
        notchView.hardwareNotch = screen.notchSize
        let f = screen.frame
        let origin = NSPoint(x: (f.midX - NotchBar.panelSize.width / 2).rounded(),
                             y: f.maxY - NotchBar.panelSize.height)
        panel.setFrame(NSRect(origin: origin, size: NotchBar.panelSize), display: false)
        guard !isVisible else {
            // Already showing, but a Space switch (one full-screen app to another) can leave the
            // panel ordered out or behind: bring it back without resetting anything.
            if !panel.isVisible || !panel.isOnActiveSpace { panel.orderFrontRegardless() }
            return
        }
        isVisible = true
        NowPlaying.log("notch shown on \(screen.localizedName), collapsed=\(notchView.collapsedIdle)")
        notchView.setAmbient(music: music, meeting: meeting, behavior: callBehavior)
        panel.orderFrontRegardless()
        startFrameDriver()
    }

    func hide() {
        guard isVisible else { return }
        isVisible = false
        frames.stop()
        removeOutsideClickMonitors()
        panel.ignoresMouseEvents = true
        current = nil
        queue.removeAll()
        notchView.reset()
        panel.orderOut(nil)
    }

    /// Shows a message in the island, then folds back to the miniature Kiko.
    func post(_ text: String, seconds: Double, urgent: Bool = false) {
        guard isVisible else { return }
        // The same message twice in a row (e.g. AirPods reporting "connected" for each
        // earbud) shows once, not back to back.
        if current?.text == text || queue.contains(where: { $0.text == text }) { return }
        if queue.count >= 3 { queue.removeFirst() }
        let note = Note(text: text, seconds: seconds, urgent: urgent)
        if current != nil {
            queue.append(note)
        } else {
            present(note)
        }
    }

    /// Test lab: make the miniature hide right away.
    func playHideAndSeek() {
        notchView.playHideAndSeek()
    }

    /// Test lab: make the miniature nibble right away.
    func playSnack() {
        notchView.playSnack()
    }

    /// Test lab: make the miniature hop right away.
    func playHop() {
        notchView.playHop()
    }

    /// Test lab: wake the miniature from her nap (yawn, then stretch).
    func playWakeUp() {
        notchView.playWakeUp()
    }

    /// One real keystroke (forwarded from Pet's typing monitor).
    func noteTyping() { notchView.noteTyping() }

    /// Start/pause the 25-minute focus timer (ring in the island).
    func toggleFocus() {
        if focusRunning {
            focusPausedRemaining = focusRemaining
            focusEndsAt = nil
            focusRunning = false
        } else {
            if focusPausedRemaining <= 0 { focusPausedRemaining = focusTotal }
            focusEndsAt = CACurrentMediaTime() + focusPausedRemaining
            focusRunning = true
        }
    }

    /// True while a timer is running or paused partway.
    var timerActive: Bool { focusRunning || focusPausedRemaining < focusTotal - 0.5 }

    /// Stops and clears the timer (back to the 25-minute default).
    func stopTimer() {
        focusRunning = false
        focusEndsAt = nil
        focusTotal = 25 * 60
        focusPausedRemaining = focusTotal
    }

    /// Adds minutes to the running or paused timer.
    func addToTimer(minutes: Double) {
        let extra = minutes * 60
        focusTotal += extra
        if focusRunning, let end = focusEndsAt { focusEndsAt = end + extra } else { focusPausedRemaining += extra }
    }

    /// Play/pause/next/previous: through Now Playing when it's available, else AppleScript
    /// to Spotify or Apple Music, whichever is running.
    func musicControl(_ action: String) {
        if let np = nowPlaying, np.available {
            switch action {
            case "next": np.next()
            case "prev": np.previous()
            default: np.togglePlay()
            }
            return
        }
        let targets: [(bundle: String, name: String)] = [("com.spotify.client", "Spotify"), ("com.apple.Music", "Music")]
        guard let target = targets.first(where: { item in
            NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == item.bundle }
        }) else { return }
        let cmd = action == "next" ? "next track" : action == "prev" ? "previous track" : "playpause"
        let script = "tell application \"\(target.name)\" to \(cmd)"
        DispatchQueue.global().async {
            NSAppleScript(source: script)?.executeAndReturnError(nil)
        }
    }

    private func present(_ note: Note) {
        current = note
        until = CACurrentMediaTime() + note.seconds
        notchView.show(text: note.text, urgent: note.urgent)
    }

    private func startFrameDriver() {
        // Drive the island from the display link (like the main pet) instead of
        // a 24 fps timer, so wandering, notes and fades move at refresh rate.
        notchView.step(now: CACurrentMediaTime())
        frames.start(for: notchView) { [weak self] now in self?.tick(now: now) }
    }

    /// The panel is click-through everywhere except exactly over the island,
    /// so clicks land on Kiko when she's there and on the app below otherwise.
    private func syncMousePassThrough() {
        let shouldIgnore = !notchView.isMouseOverClickableArea()
        if panel.ignoresMouseEvents != shouldIgnore {
            panel.ignoresMouseEvents = shouldIgnore
            notchView.window?.invalidateCursorRects(for: notchView)
        }
    }

    /// While the clicked card is open, watch for clicks anywhere else on
    /// screen and fold the card away. The panel itself stays click-through
    /// outside the island, so these monitors are how it hears about them.
    private func syncOutsideClickMonitor() {
        let shouldWatch = isVisible && notchView.panelOpen
        if shouldWatch && outsideClickMonitors.isEmpty {
            let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
            if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
                self?.handleOutsideClick()
            }) { outsideClickMonitors.append(g) }
            if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
                self?.handleOutsideClick()
                return event
            }) { outsideClickMonitors.append(l) }
        } else if !shouldWatch && !outsideClickMonitors.isEmpty {
            removeOutsideClickMonitors()
        }
    }

    private func removeOutsideClickMonitors() {
        for monitor in outsideClickMonitors {
            NSEvent.removeMonitor(monitor)
        }
        outsideClickMonitors.removeAll()
    }

    private func handleOutsideClick() {
        guard notchView.panelOpen else { return }
        let point = NSEvent.mouseLocation
        if notchView.islandScreenRect().insetBy(dx: -4, dy: -4).contains(point) { return }
        notchView.closePanel()
    }

    private func tick(now: CFTimeInterval) {
        notchView.step(now: now)
        syncMousePassThrough()
        syncOutsideClickMonitor()
        if focusRunning, let end = focusEndsAt, now >= end {
            focusRunning = false
            focusEndsAt = nil
            focusPausedRemaining = focusTotal
            post(focusTotal >= 20 * 60 ? "focus done! time for a stretch 🐾" : "time's up! ⏰", seconds: 10)
            notchView.react(.hop)
        }
        guard current != nil else { return }
        guard now >= until else { return }
        if queue.isEmpty {
            current = nil
            notchView.dismiss()
        } else {
            present(queue.removeFirst())
        }
    }
}

/// The notch itself: a flat black shape hanging from the top edge, a tiny Kiko
/// living entirely inside it, and a warm card with her face when there is
/// something to say.
private final class NotchView: NSView {
    private enum Activity {
        case idle, look, wave, eat, walk, run, peek, hide, nap, stretch, yawn, groom, hop, startled
    }

    /// Where mini Kiko sits inside the dark island.
    private struct Mini {
        let sprite: Sprite
        let rect: NSRect
    }

    private var message: String?
    private var urgent = false
    private var target: CGFloat = 0
    private var expanded: CGFloat = 0
    private var time: CFTimeInterval = 0
    private var paceNow: Double = 1
    private var lastStep: CFTimeInterval = 0

    private let sit = Sprites.get("desk_sit")
    private let sitBlink = Sprites.get("desk_sit_blink")
    private let idleInhale = Sprites.get("idle_inhale")
    private let idleExhale = Sprites.get("idle_exhale")
    private let idleBlink = Sprites.get("idle_blink")
    private let idleLookLeft = Sprites.get("idle_look_left")
    private let idleLookRight = Sprites.get("idle_look_right")
    private let idleTilt = Sprites.get("idle_tilt")
    private let idleTail = Sprites.get("idle_tail")
    private let idle20Frames = (1...20).map { Sprites.get(String(format: "idle20_%02d", $0)) }
    /// Anchor-based idle loop for the mini: micro-fidgets, breathing/drowsy,
    /// then a rare behavioral reaction, endlessly returning to the anchor.
    private static let idle20Loop: [(Int, Double)] = [
        (1, 0.3), (2, 0.15), (1, 0.3), (4, 0.4), (1, 0.3),
        (8, 0.18), (1, 0.15), (9, 0.18), (1, 0.3),
        (5, 0.4), (16, 1.2), (1, 0.3),
        (11, 0.25), (12, 0.3), (1, 0.3),
        (11, 0.2), (18, 1.2), (20, 0.5), (1, 0.3),
        (5, 0.3), (6, 1.5), (7, 0.35), (1, 0.3),
        (10, 0.3), (14, 2.5), (20, 0.8), (1, 0.6)
    ]
    private let sitSway = Sprites.get("desk_sit_sway")
    private let waveSprite = Sprites.get("desk_wave")
    private let waveSprite2 = Sprites.get("desk_wave_2")
    private let waveFrames = (1...6).map { Sprites.get("wave_\($0)") }
    private let danceFrames = (0...3).map { Sprites.get("dance_\($0)") }
    private let typingFrames = (0...3).map { Sprites.get("typing_\($0)") }
    private let yawnFrames = (1...4).map { Sprites.get("yawn_\($0)") }
    private let stretchFrames = (1...4).map { Sprites.get("stretch_\($0)") }
    private let eatSprite = Sprites.get("life_eat")
    private let eatSprite2 = Sprites.get("life_eat_2")
    private let eatEmpty = Sprites.get("life_eat_empty")
    private let curl = Sprites.get("life_curl")
    private let lookSprite = Sprites.get("play_look")
    private let ears = Sprites.get("peek_1")
    private let face = Sprites.get("peek_2")
    private let walkFrames = (1...6).map { Sprites.get("walk_\($0)") }
    private let runFrames = (1...4).map { Sprites.get("run_\($0)") }
    private let stretch = Sprites.get("desk_stretch")
    private let yawn = Sprites.get("habit_yawn")
    private let groom = Sprites.get("life_groom")
    private let hopFrames = (1...5).map { Sprites.get("hop_\($0)") }
    private let startled = Sprites.get("life_startled")
    private let peekNewFrames = (0...3).map { Sprites.get("peek_new_\($0)") }
    private let apple1 = Sprites.get("apple_1")
    private let apple2 = Sprites.get("apple_2")

    private var activity: Activity = .idle
    private var activityUntil: CFTimeInterval = 0
    private var nextActivityAt: CFTimeInterval = 0
    private var nextMouseReact: CFTimeInterval = 0
    private var cursorWasNear = false

    private var music = false
    private var meeting = false
    private var behavior: CallBehavior = .quiet
    private var tucked: CGFloat = 0
    private var tuckTarget: CGFloat = 0
    private var lean: CGFloat = 0
    private var wander: CGFloat = 0
    private var wanderTarget: CGFloat = 0
    private var wanderVelocity: CGFloat = 0
    private var stridePhase: Double = 0
    private var facing: CGFloat = 1
    private var facingBlend: CGFloat = 1
    private var wake: CGFloat = 0
    private var heartsUntil: CFTimeInterval = 0
    private var hopStartedAt: CFTimeInterval = 0
    private var peekStartedAt: CFTimeInterval = 0
    // Typing reactions from real keystrokes (counted in Pet, forwarded here).
    private var typingUntil: CFTimeInterval = -1
    private var typingEnteredAt: CFTimeInterval = 0
    private var typingStep = 0
    private var typingKeyTimes: [CFTimeInterval] = []
    // Pose cross-fade: the previous drawn mini fades under the incoming one.
    private var lastMini: Mini?
    private var fadingMini: Mini?
    private var miniChangedAt: CFTimeInterval = -10

    private var bubble: String?
    private var bubbleUntil: CFTimeInterval = 0
    private var bubbleBorn: CFTimeInterval = 0

    // Clicked-notch card: bigger Kiko, live stats and Apple/Bamboo buttons.
    private(set) var panelOpen = false
    private var mouseIsDown = false
    private var feedingKind: Food.Kind?
    private var feedingStartedAt: CFTimeInterval = 0
    private var feedingUntil: CFTimeInterval = 0
    private var panelNoteUntil: CFTimeInterval = 0
    private var lastCursorRect: NSRect = .zero

    var onSnack: (() -> Void)?
    var statsProvider: (() -> Stats)?
    var onFeed: ((Food.Kind) -> Void)?
    var focusProvider: (() -> (remaining: Double, total: Double, running: Bool))?
    var onToggleFocus: (() -> Void)?
    var onMusicControl: ((String) -> Void)?
    var onTimer: ((Double) -> Void)?
    var onTimerControl: ((String) -> Void)?
    var infoProvider: (() -> NotchBar.Info)?
    var onOpenSettings: ((String) -> Void)?
    var onDance: ((Bool) -> Void)?
    private var manualDanceUntil: CFTimeInterval = -1
    private var manualDancing: Bool { time < manualDanceUntil }
    private var panelOpenedAt: CFTimeInterval = -10

    // Live activities and always-on behaviour.
    private(set) var track: NowPlaying.Track?
    var nextEvent: KikoCalendar.Event?
    var hardwareNotch: CGSize?
    var collapsedIdle = false
    var hoverToOpen = true
    private var ambientMusic = false
    // The island's size follows these springs, for the jelly-like Dynamic Island motion.
    private var springW: CGFloat = 0, springH: CGFloat = 0, velW: CGFloat = 0, velH: CGFloat = 0
    private var springReady = false
    private var collapseBlend: CGFloat = 0
    private var hoverSince: CFTimeInterval?
    private var hoverLeftSince: CFTimeInterval?
    private var hoverOpened = false
    private var reactionUntil: CFTimeInterval = 0
    // Browsers report tiny "paused" blips while buffering or switching to full screen;
    // a song only counts as paused after 2.5 s, and a paused song stays shown for 10 min.
    // Music sparks (notes and sparkles) around dancing Kiko, in the wing and in the card.
    private struct Spark { var p: CGPoint; var v: CGVector; var life: Double; let maxLife: Double; let glyph: String; let color: NSColor; let size: CGFloat }
    private var sparks: [Spark] = []
    private var nextSparkAt: CFTimeInterval = 0
    private var wingKikoPoint: CGPoint?        // where wing Kiko is, set while drawing
    private var bigKikoRect: NSRect?           // where card Kiko is, set while drawing
    private var songLastPlaying: CFTimeInterval = -1000
    private var songPlayingState = false

    override var isOpaque: Bool { false }

    func setAmbient(music ambient: Bool, meeting: Bool, behavior: CallBehavior) {
        ambientMusic = ambient
        let music = ambient || songPlaying || manualDancing
        let meetingStarted = meeting && !self.meeting
        let musicStarted = music && !self.music
        let quietStarted = (self.meeting || self.music) && !meeting && !music
        if music != self.music || meeting != self.meeting {
            NowPlaying.log("notch state: music=\(music) (ambient=\(ambient) song=\(songPlaying)) meeting=\(meeting) visible=\(window?.isVisible ?? false)")
        }
        self.music = music
        self.meeting = meeting
        self.behavior = behavior

        if meeting {
            cancelActivity()
            tuckTarget = behavior == .hide ? 1 : 0
            if behavior == .hide { bubble = nil }
            if meetingStarted, behavior != .hide { say("🤫", for: 2.4) }
        } else if music {
            cancelActivity()
            tuckTarget = 0
            if musicStarted {
                say(["music! 🎶", "i love this 🎵", "bop bop 🎶"].randomElement()!, for: 2.4)
            }
        } else {
            tuckTarget = 0
            if quietStarted {
                nextActivityAt = time + .random(in: 5...10)
            }
        }
    }

    func show(text: String, urgent: Bool) {
        // Alerts unfold over the clicked card; the card folds away first.
        panelOpen = false
        message = text
        self.urgent = urgent
        target = 1
        activity = .idle
        activityUntil = 0
        bubble = nil
        if !meeting { tuckTarget = 0 }
        nextActivityAt = time + 10
        needsDisplay = true
    }

    func dismiss() {
        message = nil
        panelOpen = false
        target = 0
        nextActivityAt = time + .random(in: 5...10)
        needsDisplay = true
    }

    func reset() {
        message = nil
        urgent = false
        target = 0
        expanded = 0
        time = 0
        lastStep = 0
        activity = .idle
        activityUntil = 0
        nextActivityAt = 0
        nextMouseReact = 0
        cursorWasNear = false
        music = false
        meeting = false
        behavior = .quiet
        tucked = 0
        tuckTarget = 0
        lean = 0
        wander = hardwareNotch != nil ? 57 : 0        // start in the right ear, not hidden behind the notch
        wanderTarget = wander
        wanderVelocity = 0
        stridePhase = 0
        facing = 1
        facingBlend = 1
        wake = 0
        heartsUntil = 0
        hopStartedAt = 0
        peekStartedAt = 0
        typingUntil = -1
        typingEnteredAt = 0
        typingStep = 0
        typingKeyTimes = []
        lastMini = nil
        fadingMini = nil
        miniChangedAt = -10
        bubble = nil
        bubbleUntil = 0
        bubbleBorn = 0
        panelOpen = false
        mouseIsDown = false
        feedingKind = nil
        feedingStartedAt = 0
        feedingUntil = 0
        panelNoteUntil = 0
        lastCursorRect = .zero
        springReady = false
        velW = 0; velH = 0
        collapseBlend = 0
        hoverSince = nil; hoverLeftSince = nil; hoverOpened = false
        sparks = []; nextSparkAt = 0; wingKikoPoint = nil; bigKikoRect = nil
        songLastPlaying = -1000          // `time` restarts at 0 after a reset
        songPlayingState = false
        needsDisplay = true
    }

    // MARK: live activities

    private var songPlaying: Bool {
        guard track?.hasSong ?? false else { return false }
        return (track?.playing ?? false) || time - songLastPlaying < 2.5
    }
    /// A song that played in the last 10 minutes: keep it in the island, paused or not.
    private var songRecent: Bool { songShown && time - songLastPlaying < 600 }
    /// Show the music controls (and artwork) in the small island.
    private var showMusicControls: Bool { (music || songRecent) && !(meeting && behavior == .hide) }

    /// Re-evaluates the debounced play state; tells the dancing logic when it really changes.
    private func syncSongState() {
        if (track?.playing ?? false) && (track?.hasSong ?? false) { songLastPlaying = time }
        let now = songPlaying || manualDancing
        if now != songPlayingState {
            songPlayingState = now
            setAmbient(music: ambientMusic, meeting: meeting, behavior: behavior)
        }
    }
    /// A real call only hides the song when calls are set to hide Kiko.
    private var songShown: Bool { (track?.hasSong ?? false) && !(meeting && behavior == .hide) }

    /// Minutes until the next event, if it starts within 30 minutes (or is on now).
    private var eventSoonMinutes: Int? {
        guard let e = nextEvent else { return nil }
        let now = Date()
        if e.start <= now && e.end > now { return 0 }
        let m = e.start.timeIntervalSince(now) / 60
        return m <= 30 && m > -1 ? Int(ceil(m)) : nil
    }

    /// Anything worth keeping the island open for, even in always-on mode.
    private var liveActivity: Bool {
        music || songRecent || focusActive || eventSoonMinutes != nil || message != nil || panelOpen
    }

    func setTrack(_ t: NowPlaying.Track?) {
        if (t?.playing ?? false) != (track?.playing ?? false) || t == nil {
            NowPlaying.log("notch got track: \(t == nil ? "none" : "playing=\(t!.playing) \"\(t!.title.prefix(40))\"")")
        }
        track = t
        syncSongState()
        needsDisplay = true
    }

    func setManualDance(_ on: Bool, seconds: Double) {
        manualDanceUntil = on ? time + seconds : -1
        syncSongState()
    }

    func react(_ r: NotchBar.Reaction) {
        guard !meeting else { return }
        reactionUntil = time + 2.5
        switch r {
        case .hop: startHop()
        case .wave:
            activity = .wave
            activityUntil = time + 2.2
        case .startled:
            activity = .startled
            activityUntil = time + 1.6
        case .dance:
            heartsUntil = time + 1.5
        }
    }

    /// Live activities show as small "wings" either side of the notch, like the iPhone's
    /// Dynamic Island, instead of stretching the island: music > timer > upcoming event.
    private enum Wing { case music, timer, event(Int) }

    private var wing: Wing? {
        guard !panelOpen, message == nil else { return nil }
        if showMusicControls && songShown { return .music }
        if focusActive { return .timer }
        if let m = eventSoonMinutes { return .event(m) }
        return nil
    }

    private static let wingWidth: CGFloat = 40
    /// Music wings: poster + song time on the left; the right wing (same width, so the
    /// island stays centred) is Kiko's dance floor.
    private static let musicWingWidth: CGFloat = 50
    private static let timeFont = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .semibold)

    /// Where the island wants to be; springs chase this every frame.
    private func targetSize() -> CGSize {
        if panelOpen { return CGSize(width: 470, height: 178) }
        if message != nil { return CGSize(width: 384, height: 118) }
        if let w = wing {
            let base = hardwareNotch?.width ?? 150
            let h = max(hardwareNotch?.height ?? 30, 30)
            var side = Self.wingWidth
            if case .music = w { side = Self.musicWingWidth }
            return CGSize(width: base + side * 2 + 6 * smooth(wake), height: h + 2 * smooth(wake))
        }
        if collapsedIdle && !liveActivity && time > reactionUntil {
            if let n = hardwareNotch { return n }
            return CGSize(width: 190, height: 0)        // no notch: tucked away until hovered
        }
        var w: CGFloat = 256
        if let n = hardwareNotch { w = max(w, n.width + Self.earWidth * 2) }
        // Without a camera notch (e.g. MacBook Air M1) the island is a touch taller so a bigger Kiko fits.
        let h: CGFloat = hardwareNotch == nil ? 47 : 42
        return CGSize(width: w + 10 * smooth(wake), height: h + 5 * smooth(wake))
    }

    /// A damped spring, stepped in small slices so it stays stable at any frame rate.
    private func stepSpring(_ x: inout CGFloat, _ v: inout CGFloat, to target: CGFloat,
                            response: CGFloat, damping: CGFloat, dt: CGFloat) {
        let k = pow(2 * .pi / response, 2)
        let c = 4 * .pi * damping / response
        var left = dt
        while left > 0 {
            let h = min(left, 1.0 / 240)
            let a = k * (target - x) - c * v
            v += a * h
            x += v * h
            left -= h
        }
    }

    private func updateHover() {
        guard hoverToOpen, message == nil, !(meeting && behavior == .hide) else {
            hoverSince = nil; hoverLeftSince = nil
            return
        }
        let m = mouseInView()
        var zone = islandRect().insetBy(dx: -6, dy: -6)
        if zone.height < 10 {   // tucked away: a thin strip at the top edge still opens it
            zone = NSRect(x: bounds.midX - 110, y: bounds.maxY - 8, width: 220, height: 8)
        }
        let over = m.map { zone.contains($0) } ?? false
        if !panelOpen {
            if over {
                if hoverSince == nil { hoverSince = time }
                if let since = hoverSince, time - since > 0.22 {
                    openPanel()
                    hoverOpened = true
                    hoverSince = nil
                }
            } else {
                hoverSince = nil
            }
        } else if hoverOpened {
            let keep = m.map { islandRect().insetBy(dx: -16, dy: -16).contains($0) } ?? false
            if keep {
                hoverLeftSince = nil
            } else {
                if hoverLeftSince == nil { hoverLeftSince = time }
                if let since = hoverLeftSince, time - since > 0.35 {
                    closePanel()
                    hoverLeftSince = nil
                }
            }
        }
    }

    // MARK: clicking the island

    /// True while the cursor is over the island (or a press that started
    /// there is still down), so NotchBar can stop the panel ignoring clicks.
    func isMouseOverClickableArea() -> Bool {
        if mouseIsDown { return true }
        guard let m = mouseInView() else { return false }
        return islandRect().insetBy(dx: -2, dy: -2).contains(m)
    }

    /// The island's rect in screen coordinates, for outside-click detection.
    func islandScreenRect() -> NSRect {
        let windowRect = convert(islandRect(), to: nil)
        return window?.convertToScreen(windowRect) ?? windowRect
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        super.resetCursorRects()
        discardCursorRects()
        addCursorRect(islandRect(), cursor: .pointingHand)
        if panelOpen {
            let island = islandRect()
            addCursorRect(appleButtonRect(in: island), cursor: .pointingHand)
            addCursorRect(bambooButtonRect(in: island), cursor: .pointingHand)
            for r in timerChipRects(in: island) { addCursorRect(r, cursor: .pointingHand) }
            if songShown { for r in panelTransportRects(in: island) { addCursorRect(r, cursor: .pointingHand) } }
            else {
                addCursorRect(gearRect(in: island), cursor: .pointingHand)
                addCursorRect(danceButtonRect(in: island), cursor: .pointingHand)
                for (i, r) in tileRects(in: island).enumerated() where tileSettingsTab(i) != nil {
                    addCursorRect(r, cursor: .pointingHand)
                }
            }
        } else {
            let island = islandRect()
            if wing == nil && focusActive { addCursorRect(focusRect(in: island), cursor: .pointingHand) }
        }
    }

    override func mouseDown(with event: NSEvent) {
        mouseIsDown = true
        let p = convert(event.locationInWindow, from: nil)
        let island = islandRect()
        guard island.insetBy(dx: -2, dy: -2).contains(p) else { return }
        if panelOpen {
            if expanded > 0.5, appleButtonRect(in: island).contains(p) {
                feedFromPanel(.apple)
            } else if expanded > 0.5, bambooButtonRect(in: island).contains(p) {
                feedFromPanel(.bamboo)
            } else if expanded > 0.5, let i = timerChipRects(in: island).firstIndex(where: { $0.contains(p) }) {
                if focusActive {
                    onTimerControl?(["toggle", "stop", "add"][i])
                } else {
                    onTimer?([5.0, 15.0, 25.0][i])
                    heartsUntil = time + 1.2
                }
            } else if expanded > 0.5, !songShown, danceButtonRect(in: island).contains(p) {
                let start = !manualDancing
                setManualDance(start, seconds: 30)
                onDance?(start)
            } else if expanded > 0.5, !songShown, gearRect(in: island).contains(p) {
                closePanel()
                onOpenSettings?("notch")
            } else if expanded > 0.5, !songShown, let i = tileRects(in: island).firstIndex(where: { $0.contains(p) }),
                      let tab = tileSettingsTab(i) {
                closePanel()
                onOpenSettings?(tab)
            } else if expanded > 0.5, songShown,
                      let i = panelTransportRects(in: island).firstIndex(where: { $0.contains(p) }) {
                onMusicControl?(["prev", "playpause", "next"][i])
            } else if hoverOpened {
                hoverOpened = false            // a click keeps a hover-opened card open
            } else {
                closePanel()
            }
            return
        }
        // While an alert card is up, a click just lands on the island instead
        // of falling through to the app underneath. Music transport and the
        // focus ring intercept their clicks; anywhere else opens the card.
        if message == nil {
            if wing == nil && focusActive && focusRect(in: island).contains(p) {
                onToggleFocus?()
                return
            }
            openPanel()
        }
    }

    override func mouseUp(with event: NSEvent) {
        mouseIsDown = false
    }

    private func openPanel() {
        panelOpenedAt = time
        // Respect a hidden-during-call setting: no big Kiko during calls.
        guard message == nil, !(meeting && behavior == .hide) else { return }
        panelOpen = true
        target = 1
        activity = .idle
        activityUntil = 0
        bubble = nil
        tuckTarget = 0
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    func closePanel() {
        panelOpen = false
        hoverOpened = false
        if message == nil { target = 0 }
        nextActivityAt = time + .random(in: 5...10)
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    private func feedFromPanel(_ kind: Food.Kind) {
        onFeed?(kind)
        feedingKind = kind
        feedingStartedAt = time
        feedingUntil = time + (kind == .apple ? 3.2 : 3.8)
        panelNoteUntil = feedingUntil + 1.6
        needsDisplay = true
    }

    private func panelContentX(in island: NSRect) -> CGFloat { island.minX + 166 }

    private func panelContentWidth(in island: NSRect) -> CGFloat {
        max(80, island.maxX - 18 - panelContentX(in: island))
    }

    private func appleButtonRect(in island: NSRect) -> NSRect {
        NSRect(x: panelContentX(in: island), y: island.minY + 12, width: 66, height: 26)
    }

    private func bambooButtonRect(in island: NSRect) -> NSRect {
        let a = appleButtonRect(in: island)
        return NSRect(x: a.maxX + 6, y: a.minY, width: 82, height: a.height)
    }

    /// 5 / 15 / 25 minute timer chips at the bottom right of the card.
    private func timerChipRects(in island: NSRect) -> [NSRect] {
        let w: CGFloat = 36, gap: CGFloat = 5
        let x0 = island.maxX - 18 - (w * 3 + gap * 2)
        return (0..<3).map { NSRect(x: x0 + CGFloat($0) * (w + gap), y: island.minY + 12, width: w, height: 26) }
    }

    /// Prev / play-pause / next in the card's Now Playing section.
    private func panelTransportRects(in island: NSRect) -> [NSRect] {
        let cx = panelContentX(in: island) + panelContentWidth(in: island) / 2
        return (0..<3).map { NSRect(x: cx - 52 + CGFloat($0) * 38, y: island.minY + 50, width: 28, height: 28) }
    }

    /// Prev / play-pause / next buttons at the island's right edge (music).
    private func transportRects(in island: NSRect) -> [NSRect] {
        let x0 = island.maxX - 92
        return (0..<3).map { NSRect(x: x0 + CGFloat($0) * 30, y: island.midY - 13, width: 26, height: 26) }
    }

    /// Focus ring + countdown at the island's left edge (while a session is active).
    private func focusRect(in island: NSRect) -> NSRect {
        NSRect(x: island.minX + 2, y: island.midY - 14, width: 82, height: 28)
    }

    private var focusActive: Bool {
        guard let f = focusProvider?() else { return false }
        return f.running || f.remaining < f.total - 0.5
    }

    func playHideAndSeek() {
        guard !meeting, !music else { return }
        activity = .hide
        activityUntil = time + 6
        tuckTarget = 1
        say("🙈", for: 1.2)
    }

    func playSnack() {
        guard !meeting, !music, message == nil else { return }
        startSnack()
    }

    func playHop() {
        guard !meeting, !music, message == nil else { return }
        startHop()
    }

    /// One real keystroke: mini Kiko types along for a few seconds.
    func noteTyping() {
        if time >= typingUntil { typingEnteredAt = time }
        typingUntil = time + 2.5
        typingStep += 1
        typingKeyTimes.append(time)
        typingKeyTimes.removeAll { $0 < time - 1.2 }
        if typingKeyTimes.count > 24 { typingKeyTimes.removeFirst(typingKeyTimes.count - 24) }
    }

    func playWakeUp() {
        guard !meeting, !music, message == nil else { return }
        activity = .yawn
        activityUntil = time + 3.0
        tuckTarget = 0
        say("z z Z", for: 2.2)
    }

    func step(now: CFTimeInterval) {
        if lastStep == 0 { lastStep = now }
        let dt = min(0.05, max(0, now - lastStep))
        lastStep = now
        time += dt
        paceNow = KikoPace.multiplier
        if nextActivityAt == 0 { nextActivityAt = time + .random(in: 4...8) }

        let rate: CGFloat = target > expanded ? 7 : 5
        expanded += (target - expanded) * min(1, CGFloat(dt) * rate)
        if abs(target - expanded) < 0.003 { expanded = target }
        if bubble != nil, time >= bubbleUntil { bubble = nil }

        let tuckRate: CGFloat = tuckTarget > tucked ? 8 : 5
        tucked += (tuckTarget - tucked) * min(1, CGFloat(dt) * tuckRate)
        if abs(tuckTarget - tucked) < 0.002 { tucked = tuckTarget }

        syncSongState()
        updateSparks(dt)
        updateMini(dt)

        let goal = targetSize()
        if !springReady {
            springW = goal.width; springH = goal.height; velW = 0; velH = 0
            springReady = true
        }
        // Width leads and overshoots a little; height follows slightly softer: a jelly-like morph.
        let calm = KikoMovement.reduceMotion
        stepSpring(&springW, &velW, to: goal.width, response: 0.42, damping: calm ? 1 : 0.68, dt: CGFloat(dt))
        stepSpring(&springH, &velH, to: goal.height, response: 0.5, damping: calm ? 1 : 0.76, dt: CGFloat(dt))
        let collapseGoal: CGFloat = (collapsedIdle && !liveActivity && time > reactionUntil) ? 1 : 0
        collapseBlend += (collapseGoal - collapseBlend) * min(1, CGFloat(dt) * 9)
        updateHover()

        // Turn smoothly through edge-on instead of mirror-flipping instantly.
        let desiredFacing: CGFloat = (activity == .walk || activity == .run) ? facing : 1
        facingBlend += (desiredFacing - facingBlend) * min(1, CGFloat(dt) * 9)
        if abs(desiredFacing - facingBlend) < 0.01 { facingBlend = desiredFacing }

        let cursorRect = islandRect()
        if cursorRect != lastCursorRect {
            lastCursorRect = cursorRect
            window?.invalidateCursorRects(for: self)
        }

        needsDisplay = true
    }

    // MARK: mini behaviour

    private func updateMini(_ dt: CFTimeInterval) {
        let island = islandRect()
        let mouse = mouseInView()
        let near = mouse.map { distance($0, to: CGPoint(x: island.midX, y: island.minY + 16)) < 120 } ?? false
        let messageOpen = expanded > 0.02

        let leanTarget: CGFloat = (!messageOpen && near && !meeting && !music)
            ? min(1, max(-1, ((mouse?.x ?? island.midX) - island.midX) / 150))
            : 0
        lean += (leanTarget - lean) * min(1, CGFloat(dt) * 5)

        // The island perks up a little when your cursor comes close.
        let wakeTarget: CGFloat = (near && !messageOpen && !meeting && !music) ? 1 : 0
        wake += (wakeTarget - wake) * min(1, CGFloat(dt) * 4)

        guard !messageOpen else {
            cursorWasNear = near
            return
        }

        updateWander(dt)

        if meeting {
            tuckTarget = behavior == .hide ? 1 : 0
        } else if music {
            cancelActivity()
            tuckTarget = 0
            let spot: CGFloat = hardwareNotch != nil ? 57 : 0   // right ear beside the notch, or the centre
            wander += (spot - wander) * min(1, CGFloat(dt) * 3)
        } else {
            if activity != .idle, time >= activityUntil { finishActivity() }
            // While she is hiding, coming close always counts as finding her,
            // even if the usual mouse-reaction cooldown hasn't passed yet.
            let canReact = activity == .hide || activity == .nap || time >= nextMouseReact
            if near, !cursorWasNear, canReact { reactToMouse() }
            if activity == .idle, time >= nextActivityAt { startRandomActivity(near: near) }
        }

        cursorWasNear = near
    }

    /// Pads back and forth across the inside of the island while walking or
    /// running, steering with limited acceleration so starts, stops and turns
    /// ease in and out. The stride cycle advances by distance travelled, so
    /// her legs slow down as she does.
    private func updateWander(_ dt: CFTimeInterval) {
        guard activity == .walk || activity == .run else {
            wanderVelocity = 0
            return
        }
        let isRun = activity == .run
        let maxSpeed: CGFloat = isRun ? 62 : 20
        // Long strides: at 20pt/s walking cycles ~4 poses/s and running
        // ~7/s, instead of the frantic 9/16 per second this had before.
        let stride: Double = isRun ? 9.0 : 4.6
        let delta = wanderTarget - wander
        // Desired speed shrinks near the target, so she glides to a stop there.
        let desired = min(maxSpeed, max(-maxSpeed, delta * (isRun ? 3.0 : 2.2)))
        let accel: CGFloat = isRun ? 300 : 110
        let dv = desired - wanderVelocity
        let limit = accel * CGFloat(dt)
        wanderVelocity += min(limit, max(-limit, dv))

        let step = wanderVelocity * CGFloat(dt)
        if abs(step) >= abs(delta) {
            wander = wanderTarget
            wanderVelocity = 0
            stridePhase += Double(abs(delta) / CGFloat(stride))
            wanderTarget = nextWanderTarget()
            facing = wanderTarget >= wander ? 1 : -1
            return
        }
        wander += step
        stridePhase += Double(abs(step) / CGFloat(stride))
        if abs(wanderVelocity) > 1.5 { facing = wanderVelocity > 0 ? 1 : -1 }
    }

    /// Width of the visible "ears" either side of the camera notch, where mini Kiko lives.
    private static let earWidth: CGFloat = 72
    /// With a camera notch, her resting spots are in the ears (the middle is hidden behind the
    /// cutout, so she only passes through it, as if walking behind the notch).
    private var restRange: ClosedRange<CGFloat> { hardwareNotch != nil ? 52...62 : 25...62 }

    private func nextWanderTarget() -> CGFloat {
        let limit: CGFloat = 62
        if hardwareNotch != nil {
            // Mostly shuffle about in the same ear; now and then cross behind the notch to the other one.
            let side: CGFloat = (Double.random(in: 0..<1) < 0.35) == (wander >= 0) ? -1 : 1
            return side * CGFloat.random(in: restRange)
        }
        var target = CGFloat.random(in: -limit...limit)
        if abs(target - wander) < 25 {
            let away: CGFloat = wander >= 0 ? -1 : 1
            target = away * CGFloat.random(in: 25...limit)
        }
        return target
    }

    private func startRandomActivity(near: Bool) {
        guard !meeting, !music, message == nil else { return }

        if near {
            activity = Bool.random() ? .wave : .look
            activityUntil = time + .random(in: 1.6...2.6)
            tuckTarget = 0
            if activity == .wave { say(["hi!", "boop!", "hehe", "so close!"].randomElement()!, for: 1.5) }
            return
        }

        let roll = Int.random(in: 0..<100)
        if roll < 12 {
            activity = .look
            activityUntil = time + .random(in: 2.0...3.4)
            tuckTarget = 0
        } else if roll < 23 {
            activity = .wave
            activityUntil = time + .random(in: 1.4...2.0)
            tuckTarget = 0
            say(["hi!", "hehe", "hello!", "boop"].randomElement()!, for: 1.5)
        } else if roll < 33 {
            startSnack()
        } else if roll < 46 {
            startWalk()
        } else if roll < 55 {
            startRun()
        } else if roll < 62 {
            startPeek()
        } else if roll < 70 {
            startHop()
        } else if roll < 77 {
            startGroom()
        } else if roll < 84 {
            startStretch()
        } else if roll < 92 {
            activity = .hide
            activityUntil = time + .random(in: 5.0...9.0)
            tuckTarget = 1
            say("🙈", for: 1.2)
        } else {
            startNap()
        }
    }

    private func startWalk() {
        activity = .walk
        activityUntil = time + .random(in: 2.4...4.6)
        tuckTarget = 0
        stridePhase = 0
        wanderVelocity = 0
        wanderTarget = nextWanderTarget()
        facing = wanderTarget >= wander ? 1 : -1
    }

    private func startRun() {
        activity = .run
        activityUntil = time + .random(in: 2.2...3.6)
        tuckTarget = 0
        stridePhase = 0
        wanderVelocity = 0
        // Dash to the far side of the notch so she crosses it.
        let side: CGFloat = wander >= 0 ? -1 : 1
        wanderTarget = side * CGFloat.random(in: hardwareNotch != nil ? 54...62 : 45...62)
        facing = wanderTarget >= wander ? 1 : -1
    }

    private func startPeek() {
        activity = .peek
        activityUntil = time + .random(in: 3.2...4.5)
        tuckTarget = 0
        peekStartedAt = time
        // Pop up from a random spot along the floor.
        wander = hardwareNotch != nil ? (Bool.random() ? 1 : -1) * CGFloat.random(in: restRange) : CGFloat.random(in: -40...40)
        say("👀", for: 1.4)
    }

    private func startHop() {
        activity = .hop
        activityUntil = time + .random(in: 1.8...3.0)
        tuckTarget = 0
        hopStartedAt = time
        say("boing!", for: 1.6)
    }

    private func startGroom() {
        activity = .groom
        activityUntil = time + .random(in: 2.8...4.4)
        tuckTarget = 0
        say("✨", for: 1.4)
    }

    private func startStretch() {
        activity = .stretch
        activityUntil = time + .random(in: 2.5...3.8)
        tuckTarget = 0
        say("stretch~", for: 1.8)
    }

    private func startNap() {
        activity = .nap
        activityUntil = time + .random(in: 12...22)
        tuckTarget = 0
        say("z z z", for: 3.0)
    }

    private func startSnack() {
        guard !meeting, !music, message == nil else { return }
        activity = .eat
        activityUntil = time + 4.2
        tuckTarget = 0
        say(Bool.random() ? "munch munch" : "nom nom 🎋", for: 3.8)
        onSnack?()
    }

    private func finishActivity() {
        let ended = activity
        activity = .idle
        tuckTarget = 0
        bubble = nil
        if ended == .nap {
            // Wake up gently: yawn, then stretch, then back to idle.
            activity = .yawn
            activityUntil = time + .random(in: 2.6...3.6)
            say("z z Z", for: 2.2)
            return
        }
        if ended == .yawn {
            activity = .stretch
            activityUntil = time + .random(in: 2.4...3.4)
            say("stretch~", for: 1.8)
            return
        }
        if ended == .run {
            // Chain into the next activity quickly instead of sitting idle
            // for seconds right after a run.
            nextActivityAt = time + .random(in: 1...2.5)
            return
        }
        nextActivityAt = time + .random(in: 4...9)
    }

    private func cancelActivity() {
        guard activity != .idle else { return }
        activity = .idle
        activityUntil = 0
        bubble = nil
    }

    private func reactToMouse() {
        nextMouseReact = time + .random(in: 14...24)
        guard activity != .eat else { return }

        let wasHidden = activity == .hide || activity == .nap
        if wasHidden {
            // Waking from a nap or popping out of a hiding spot startles her
            // for a beat before she waves.
            activity = .startled
            activityUntil = time + 1.0
            tuckTarget = 0
            say("found me!", for: 1.8)
            return
        }
        say(["hi!", "boop!", "hehe", "you found me!"].randomElement()!, for: 1.6)
        activity = .wave
        activityUntil = time + 1.8
        tuckTarget = 0
        heartsUntil = time + 1.4
    }

    private func say(_ text: String, for seconds: Double) {
        bubble = text
        bubbleBorn = time
        bubbleUntil = time + seconds
    }

    private func mouseInView() -> CGPoint? {
        guard let window = window else { return nil }
        return convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
    }

    private func distance(_ a: CGPoint, to b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    // MARK: drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill(using: .copy)

        let e = smooth(expanded)
        let island = islandRect()

        // The dark island is the container: everything she does happens on top
        // of it and is clipped to its outline, so nothing hangs below it.
        drawIsland(island)

        let currentWing = wing
        if let w = currentWing {
            NSGraphicsContext.saveGraphicsState()
            islandPath(island).addClip()
            drawWing(w, island: island, alpha: 1 - min(1, e * 6))
            NSGraphicsContext.restoreGraphicsState()
        }

        let miniAlpha = (1 - min(1, e * 6)) * (1 - collapseBlend) * (currentWing == nil ? 1 : 0)
        if miniAlpha > 0.01 && island.height > 8 {
            NSGraphicsContext.saveGraphicsState()
            islandPath(island).addClip()

            let mini = makeMini(in: island)
            drawMini(mini, alpha: miniAlpha)

            if e < 0.05, let text = bubble {
                let fadeIn = smooth(CGFloat((time - bubbleBorn) / 0.18))
                let fadeOut = smooth(CGFloat((bubbleUntil - time) / 0.28))
                drawBubble(text, beside: mini, island: island, alpha: miniAlpha * fadeIn * fadeOut)
            }
            if music && !meeting && tucked < 0.08 {
                drawNotes(in: island, around: mini, alpha: miniAlpha)
            }
            if activity == .eat && tucked < 0.08 {
                drawCrumbs(in: island, around: mini, alpha: miniAlpha)
            }
            if activity == .nap && tucked < 0.08 && bubble == nil {
                drawZzz(in: island, around: mini, alpha: miniAlpha)
            }
            if time < heartsUntil {
                drawHearts(in: island, around: mini, alpha: miniAlpha)
            }

            let earsAlpha = (meeting && behavior == .hide) ? 0
                : smooth((tucked - 0.3) / 0.7) * miniAlpha
            drawEars(in: island, at: mini.rect.midX, alpha: earsAlpha)

            drawFocusRing(in: island, alpha: miniAlpha)
            if showMusicControls {
                drawTransport(in: island, alpha: miniAlpha)
                if songShown && !focusActive { drawArtworkThumb(in: island, alpha: miniAlpha) }
            } else if let mins = eventSoonMinutes, !focusActive {
                drawEventChip(minutes: mins, in: island, alpha: miniAlpha)
            }

            NSGraphicsContext.restoreGraphicsState()
        }

        drawMessage(in: island, alpha: min(1, max(0, (e - 0.35) / 0.55)))
        if panelOpen {
            drawPanel(in: island, alpha: min(1, max(0, (e - 0.35) / 0.55)))
        }
        drawSparks(in: island)
    }

    private func smooth(_ t: CGFloat) -> CGFloat {
        let x = min(1, max(0, t))
        return x * x * (3 - 2 * x)
    }

    private func islandRect() -> NSRect {
        let goal = targetSize()
        let w = max(0, min(bounds.width, springReady ? springW : goal.width))
        let h = max(0, min(bounds.height, springReady ? springH : goal.height))
        return NSRect(x: (bounds.width - w) / 2, y: bounds.maxY - h, width: w, height: h)
    }

    private func isBlinking() -> Bool {
        let c = (time * paceNow).truncatingRemainder(dividingBy: 4.4)
        return c < 0.2 || (c > 0.42 && c < 0.56)   // occasional double-blink
    }

    private func currentSprite() -> Sprite {
        if meeting { return sit }
        if music {
            let beat = Int(time * 1.55 * paceNow)
            return Sprites.get(Sprites.danceFrame(beat: beat))
        }
        switch activity {
        case .wave:
            return waveFrames[Int(time * 2.6 * paceNow) % waveFrames.count]
        case .look:
            return lookSprite
        case .eat:
            // The last beat of a snack shows her with the empty stalk.
            if activityUntil - time < 1.2 { return eatEmpty }
            return Int(time * 2 * paceNow) % 2 == 0 ? eatSprite : eatSprite2
        case .walk:
            return walkFrames[Int(stridePhase) % walkFrames.count]
        case .run:
            return runFrames[Int(stridePhase) % runFrames.count]
        case .peek:
            // Sneak (low) → pop up → curious tilt hold → happy duck, looping.
            let elapsed = max(0, time - peekStartedAt).truncatingRemainder(dividingBy: 3.4 * (1 / max(0.6, paceNow)))
            let idx = elapsed < 0.7 ? 0 : elapsed < 1.6 ? 1 : elapsed < 2.8 ? 2 : 3
            return peekNewFrames[idx]
        case .stretch:
            return stretchFrames[Int(time * 1.6 * paceNow) % stretchFrames.count]
        case .yawn:
            return yawnFrames[Int(time * 1.6 * paceNow) % yawnFrames.count]
        case .groom:
            return groom
        case .hop:
            let elapsed = max(0, time - hopStartedAt)
            return hopFrames[Int(elapsed * 5 * paceNow) % hopFrames.count]
        case .startled:
            return startled
        case .nap:
            return curl
        case .hide:
            return isBlinking() ? sitBlink : sit
        case .idle:
            // Typing along with you: ready pose, then taps per keystroke,
            // deep-focus frame while the keys are flying.
            if time < typingUntil {
                if time - typingEnteredAt < 0.5 { return typingFrames[0] }
                typingKeyTimes.removeAll { $0 < time - 1.2 }
                if typingKeyTimes.count >= 8 { return typingFrames[3] }
                return [typingFrames[1], typingFrames[2], typingFrames[3], typingFrames[2]][typingStep % 4]
            }
            // 20-frame idle sequencer loop (anchor-based micro-reactions,
            // breathing/drowsy, rare behavioral) — always returning to the
            // neutral anchor frame between reactions.
            if lean < -0.35 { return idleLookLeft }
            if lean > 0.35 { return idleLookRight }
            let totalDur = Self.idle20Loop.reduce(0) { $0 + $1.1 }
            var t = (time * paceNow).truncatingRemainder(dividingBy: totalDur)
            for (frame, dur) in Self.idle20Loop {
                if t < dur { return idle20Frames[frame - 1] }
                t -= dur
            }
            return idle20Frames[0]
        }
    }

    private func makeMini(in island: NSRect) -> Mini {
        let sprite = currentSprite()
        // Scaled down with the island: a 32pt Kiko still has a visible face,
        // paws and tail, while leaving headroom for a bubble inside the notch.
        var h: CGFloat
        if sprite === curl {
            // Gentle breathing while she naps.
            h = 27 + CGFloat(sin(time * 1.6)) * 0.5
        } else if sprite === lookSprite {
            h = 26
        } else if activity == .walk {
            h = 24
        } else if activity == .run {
            h = 26
        } else if activity == .hop {
            h = 28
        } else if activity == .peek {
            h = 38
        } else if sprite === sit || sprite === sitBlink || sprite === idleInhale || sprite === idleExhale || sprite === idleBlink || sprite === idleLookLeft || sprite === idleLookRight || sprite === idleTilt || sprite === idleTail || idle20Frames.contains(where: { $0 === sprite }) || typingFrames.contains(where: { $0 === sprite }) {
            // Quiet breathing while sitting in the island.
            h = 32 + CGFloat(sin(time * 3.4)) * 0.5
        } else {
            h = 32
        }
        // Bigger so she's easy to notice: beside a camera notch she has the full height of the
        // ears; without a notch the island is a little taller for her.
        let big: CGFloat = hardwareNotch != nil ? 1.3 : 1.25
        h *= big
        let w = h * sprite.units.width / sprite.units.height
        var centerX = island.midX - 18 + wander + lean * 8
        if hardwareNotch != nil {
            // Spread her wander across the whole island: the ears either side of the notch.
            let half = island.width / 2 - 6
            centerX = island.midX + (wander / 62) * max(0, half - w / 2) + lean * 8
        }
        var y = island.minY

        // A tiny bounce while dancing, running or waving keeps her lively.
        if music && !meeting {
            y += abs(CGFloat(sin(time * 3.2))) * 1.9
        } else if activity == .wave {
            y += abs(CGFloat(sin(time * 6))) * 0.7
        } else if activity == .hop {
            // Bounce from the hop's own start so she leaves the floor instead
            // of teleporting to wherever the sine happened to be.
            let elapsed = max(0, time - hopStartedAt)
            y += abs(CGFloat(sin(elapsed * 6))) * 3.2
        } else if activity == .walk {
            y += abs(CGFloat(sin(stridePhase * .pi / 2))) * 0.5
        } else if activity == .run {
            y += abs(CGFloat(sin(stridePhase * .pi / 2))) * 1.0
        } else if time < typingUntil {
            y += abs(CGFloat(sin(time * 10 * paceNow))) * 0.5
        } else if activity == .peek {
            // Sink the face so the ledge line in the sprite is clipped by the
            // notch floor and only her peeking face and paws show.
            y -= 7
        }
        // Ducking for hide-and-seek sinks her through the island floor; only
        // the ears drawn afterwards remain visible.
        y -= tucked * 10

        let result = Mini(sprite: sprite,
                          rect: NSRect(x: centerX - w / 2, y: y, width: w, height: h))
        // Remember the outgoing pose so drawMini can cross-fade into this one.
        if let last = lastMini, last.sprite !== result.sprite {
            fadingMini = last
            miniChangedAt = time
        }
        lastMini = result
        return result
    }

    private func drawMini(_ mini: Mini, alpha: CGFloat) {
        var angle: CGFloat = 0
        if meeting {
            angle = 0
        } else if music {
            angle = CGFloat(sin(time * 6.3)) * 3.2
        } else if activity == .wave {
            angle = CGFloat(sin(time * 8)) * 3.5
        } else if activity == .look {
            angle = lean * 3
        } else if activity == .startled {
            // A quick shiver when she is startled awake.
            angle = CGFloat(sin(time * 42)) * 2.5
        } else if activity == .walk || activity == .run || activity == .peek || activity == .hop {
            angle = 0
        } else {
            angle = CGFloat(sin(time * 1.1)) * 1.2 + lean * 3
        }

        // Cross-fade pose changes: outgoing pose underneath, incoming on top.
        let transitionDuration: CFTimeInterval = (activity == .walk || activity == .run || activity == .hop) ? 0.05 : 0.12
        var blend: CGFloat = 1
        if fadingMini != nil {
            blend = smooth(CGFloat((time - miniChangedAt) / CGFloat(transitionDuration)))
            if blend >= 1 { fadingMini = nil }
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.imageInterpolation = .high
        if angle != 0 {
            let t = NSAffineTransform()
            t.translateX(by: mini.rect.midX, yBy: mini.rect.minY)
            t.rotate(byDegrees: -angle)
            t.translateX(by: -mini.rect.midX, yBy: -mini.rect.minY)
            t.concat()
        }
        // Walk and run sprites face right; turn through edge-on to face left.
        if activity == .walk || activity == .run, facingBlend != 1 {
            let f = NSAffineTransform()
            f.translateX(by: mini.rect.midX, yBy: 0)
            f.scaleX(by: facingBlend, yBy: 1)
            f.translateX(by: -mini.rect.midX, yBy: 0)
            f.concat()
        }
        if let fading = fadingMini, blend < 1 {
            fading.sprite.image.draw(in: fading.rect, from: .zero, operation: .sourceOver,
                                     fraction: alpha * (1 - tucked))
        }
        mini.sprite.image.draw(in: mini.rect, from: .zero, operation: .sourceOver,
                               fraction: alpha * (1 - tucked) * blend)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Small transport buttons (prev / play-pause / next) at the island's right edge.
    private func drawTransport(in island: NSRect, alpha: CGFloat) {
        let rects = transportRects(in: island)
        let glyphColor = NSColor(calibratedWhite: 1, alpha: 0.92 * alpha)
        for (i, r) in rects.enumerated() {
            NSColor(calibratedWhite: 1, alpha: 0.10 * alpha).setFill()
            NSBezierPath(ovalIn: r).fill()
            NSColor(calibratedWhite: 1, alpha: 0.16 * alpha).setStroke()
            let ring = NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5))
            ring.lineWidth = 1
            ring.stroke()
            // Middle button: pause while music plays, play when a recent song is paused.
            let glyph = i == 1 ? (music ? 1 : 3) : i
            drawTransportGlyph(glyph, center: NSPoint(x: r.midX, y: r.midY), color: glyphColor)
        }
    }

    private func drawTransportGlyph(_ kind: Int, center: NSPoint, color: NSColor) {
        color.setFill()
        let h: CGFloat = 9
        func triangle(_ dir: CGFloat) {
            let p = NSBezierPath()
            p.move(to: NSPoint(x: center.x - 4.5 * dir, y: center.y - h / 2))
            p.line(to: NSPoint(x: center.x - 4.5 * dir, y: center.y + h / 2))
            p.line(to: NSPoint(x: center.x + 5.5 * dir, y: center.y))
            p.close()
            p.fill()
        }
        switch kind {
        case 0: // previous: bar + left triangle
            NSBezierPath(rect: NSRect(x: center.x - 6, y: center.y - h / 2, width: 2.4, height: h)).fill()
            triangle(-1)
        case 1: // pause (music is playing when controls show)
            NSBezierPath(rect: NSRect(x: center.x - 4.5, y: center.y - h / 2, width: 3, height: h)).fill()
            NSBezierPath(rect: NSRect(x: center.x + 1.5, y: center.y - h / 2, width: 3, height: h)).fill()
        case 3: // play
            triangle(1)
        default: // next: right triangle + bar
            triangle(1)
            NSBezierPath(rect: NSRect(x: center.x + 3.6, y: center.y - h / 2, width: 2.4, height: h)).fill()
        }
    }

    /// Focus countdown ring at the island's left edge: a progress arc
    /// (elapsed fraction) around the remaining time.
    private func drawFocusRing(in island: NSRect, alpha: CGFloat) {
        guard let f = focusProvider?(), f.running || f.remaining < f.total - 0.5 else { return }
        let center = NSPoint(x: island.minX + 20, y: island.midY)
        let radius: CGFloat = 11

        NSColor(calibratedWhite: 1, alpha: 0.15 * alpha).setStroke()
        let track = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                                width: radius * 2, height: radius * 2))
        track.lineWidth = 2.5
        track.stroke()

        let frac = f.total > 0 ? min(1, max(0, 1 - f.remaining / f.total)) : 0
        if frac > 0.003 {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius,
                          startAngle: 90, endAngle: 90 - 360 * frac, clockwise: true)
            NSColor(calibratedRed: 1, green: 0.72, blue: 0.35, alpha: alpha).setStroke()
            arc.lineWidth = 2.5
            arc.lineCapStyle = .round
            arc.stroke()
        }

        let secs = Int(ceil(f.remaining))
        let text = String(format: "%d:%02d", secs / 60, secs % 60)
        (text as NSString).draw(at: NSPoint(x: center.x + 16, y: center.y - 5), withAttributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: NSColor(calibratedWhite: 0.92, alpha: alpha)
        ])
    }

    private func drawNotes(in island: NSRect, around mini: Mini, alpha: CGFloat) {
        let font = NSFont.systemFont(ofSize: 8.5, weight: .bold)
        for i in 0..<4 {
            let phase = (time * 0.5 + Double(i) * 0.24).truncatingRemainder(dividingBy: 1)
            let side: CGFloat = i % 2 == 0 ? 1 : -1
            let x = mini.rect.midX + side * 32
                + CGFloat(sin(time * 1.8 + Double(i) * 1.9)) * 5
            let y = island.minY + 8 + CGFloat(phase) * 27
            let a = (1 - phase) * 0.85 * alpha
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor(calibratedRed: 1, green: 0.66, blue: 0.4, alpha: a)
            ]
            ("♪" as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attrs)
        }
    }

    /// Two little hearts float up when she is glad to see you.
    private func drawHearts(in island: NSRect, around mini: Mini, alpha: CGFloat) {
        let left = 1 - (heartsUntil - time) / 1.4
        for i in 0..<2 {
            let phase = min(1, max(0, left - Double(i) * 0.25))
            guard phase < 1 else { continue }
            let x = mini.rect.midX + (i == 0 ? -14 : 14) + CGFloat(sin(time * 3 + Double(i) * 2)) * 3
            let y = mini.rect.maxY - 6 + CGFloat(phase) * 22
            let size: CGFloat = 7 + CGFloat(phase) * 2
            let a = CGFloat(1 - phase) * 0.9 * alpha
            let heart = NSBezierPath()
            heart.move(to: NSPoint(x: x, y: y - size * 0.35))
            heart.curve(to: NSPoint(x: x, y: y + size * 0.45),
                        controlPoint1: NSPoint(x: x - size * 0.55, y: y + size * 0.15),
                        controlPoint2: NSPoint(x: x - size * 0.35, y: y + size * 0.55))
            heart.curve(to: NSPoint(x: x, y: y - size * 0.35),
                        controlPoint1: NSPoint(x: x + size * 0.35, y: y + size * 0.55),
                        controlPoint2: NSPoint(x: x + size * 0.55, y: y + size * 0.15))
            heart.close()
            NSColor(calibratedRed: 1, green: 0.5, blue: 0.55, alpha: a).setFill()
            heart.fill()
        }
    }

    /// Little crumbs tumble from her mouth to the floor while she nibbles.
    private func drawCrumbs(in island: NSRect, around mini: Mini, alpha: CGFloat) {
        let font = NSFont.systemFont(ofSize: 6.5, weight: .bold)
        for i in 0..<3 {
            let phase = (time * 1.4 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
            let x = mini.rect.midX + CGFloat(sin(time * 2 + Double(i) * 2.4)) * 5 + CGFloat(i - 1) * 5
            // Start at her mouth and drop to the floor.
            let y = mini.rect.minY + 20 - CGFloat(phase) * 17
            let a = (1 - phase) * 0.8 * alpha
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor(calibratedRed: 0.9, green: 0.75, blue: 0.45, alpha: a)
            ]
            ("·" as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attrs)
        }
    }

    /// Slow floating z's drift up from her while she sleeps.
    private func drawZzz(in island: NSRect, around mini: Mini, alpha: CGFloat) {
        let font = NSFont.systemFont(ofSize: 8, weight: .bold)
        for i in 0..<3 {
            let phase = (time * 0.35 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1)
            let x = mini.rect.maxX - 6 + CGFloat(phase) * 13 + CGFloat(i) * 2
            let y = mini.rect.maxY - 6 + CGFloat(phase) * 20
            let a = CGFloat(sin(Double(phase) * .pi)) * 0.8 * alpha
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor(calibratedWhite: 0.9, alpha: a)
            ]
            ("z" as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attrs)
        }
    }

    private func drawBubble(_ text: String, beside mini: Mini, island: NSRect, alpha: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .semibold),
            .foregroundColor: NSColor(red: 0.27, green: 0.16, blue: 0.11, alpha: alpha)
        ]
        let bound = (text as NSString).boundingRect(with: NSSize(width: 86, height: 100),
                                                    options: [.usesLineFragmentOrigin], attributes: attrs)
        let w = max(30, ceil(bound.width) + 12)
        let h = max(18, ceil(bound.height) + 6)

        // Most bubbles sit beside her face. When she is curled up or hiding,
        // the bubble floats above her instead and points down.
        let sitsAbove = activity == .hide || activity == .nap
        let r: NSRect
        let tail = NSBezierPath()

        if sitsAbove {
            let wantX = mini.rect.midX + (activity == .hide ? 0 : 40)
            let x = min(max(wantX - w / 2, island.minX + 5), island.maxX - 5 - w)
            let y = min(island.maxY - 4 - h,
                        activity == .hide ? island.minY + 19 : island.minY + 23)
            r = NSRect(x: x, y: y, width: w, height: h)
            let tx = min(max(mini.rect.midX + (activity == .hide ? 0 : 12),
                             r.minX + 8), r.maxX - 8)
            tail.move(to: NSPoint(x: tx - 3.5, y: r.minY + 1))
            tail.line(to: NSPoint(x: tx, y: r.minY - 4))
            tail.line(to: NSPoint(x: tx + 3.5, y: r.minY + 1))
        } else {
            let gap: CGFloat = 4
            var onRight = true
            var x = mini.rect.maxX + gap
            if x + w > island.maxX - 5 {
                onRight = false
                x = mini.rect.minX - gap - w
            }
            x = min(max(x, island.minX + 5), island.maxX - 5 - w)

            let yMin = island.minY + 4
            let yMax = island.maxY - 4 - h
            let y = min(yMax, max(yMin, mini.rect.midY - h / 2))
            r = NSRect(x: x, y: y, width: w, height: h)

            let ty = min(r.maxY - 7, max(r.minY + 7, mini.rect.midY))
            if onRight {
                tail.move(to: NSPoint(x: r.minX + 1, y: ty))
                tail.line(to: NSPoint(x: r.minX - 4, y: ty + 3))
                tail.line(to: NSPoint(x: r.minX - 4, y: ty - 3))
            } else {
                tail.move(to: NSPoint(x: r.maxX - 1, y: ty))
                tail.line(to: NSPoint(x: r.maxX + 4, y: ty + 3))
                tail.line(to: NSPoint(x: r.maxX + 4, y: ty - 3))
            }
        }
        tail.close()

        let path = NSBezierPath(roundedRect: r, xRadius: 7, yRadius: 7)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(red: 0.35, green: 0.18, blue: 0.08, alpha: 0.25)
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.set()
        NSColor(red: 1, green: 0.985, blue: 0.96, alpha: 0.98 * alpha).setFill()
        path.fill()
        tail.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor(red: 0.95, green: 0.85, blue: 0.76, alpha: alpha).setStroke()
        path.lineWidth = 1
        path.stroke()
        (text as NSString).draw(with: r.insetBy(dx: 6, dy: 3),
                                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                attributes: attrs)
    }

    private func islandPath(_ r: NSRect) -> NSBezierPath {
        let radius = max(0, min(14, r.height / 2, r.width / 2))
        let p = NSBezierPath()
        p.move(to: NSPoint(x: r.minX, y: r.maxY))
        p.line(to: NSPoint(x: r.minX, y: r.minY + radius))
        p.appendArc(withCenter: NSPoint(x: r.minX + radius, y: r.minY + radius),
                    radius: radius, startAngle: 180, endAngle: 270, clockwise: false)
        p.line(to: NSPoint(x: r.maxX - radius, y: r.minY))
        p.appendArc(withCenter: NSPoint(x: r.maxX - radius, y: r.minY + radius),
                    radius: radius, startAngle: 270, endAngle: 360, clockwise: false)
        p.line(to: NSPoint(x: r.maxX, y: r.maxY))
        p.close()
        return p
    }

    private func drawIsland(_ r: NSRect) {
        // A clean, hard-edged black notch: no drop shadow and no outline, so
        // there is no fuzzy halo around it on any background.
        let path = islandPath(r)
        NSColor.black.setFill()
        path.fill()

        // A faint warm pool of light on the floor where she plays, clipped to
        // the notch so it never bleeds onto the desktop.
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        let pool = NSBezierPath(ovalIn: NSRect(x: r.midX + wander - 55,
                                               y: r.minY - 10, width: 110, height: 24))
        NSColor(calibratedRed: 1, green: 0.72, blue: 0.45, alpha: 0.05).setFill()
        pool.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Just the top of her head and ears, peeking over the island floor.
    private func drawEars(in island: NSRect, at x: CGFloat, alpha: CGFloat) {
        guard alpha > 0.01 else { return }
        let image = ears.image
        let w: CGFloat = 50
        let h = w * image.size.height / image.size.width
        let bob = CGFloat(sin(time * 1.6)) * 1.0
        // The peek sprite has transparent space above the ears; sink the frame
        // so only the ear band sits above the island's bottom edge.
        let r = NSRect(x: x - w / 2, y: island.minY - h * 0.088 + bob,
                       width: w, height: h)
        image.draw(in: r, from: .zero, operation: .sourceOver, fraction: alpha)
    }

    private func drawMessage(in island: NSRect, alpha: CGFloat) {
        guard let message = message, alpha > 0.01 else { return }

        let side = min(70, island.height - 24)
        let avatar = NSRect(x: island.minX + 18, y: island.midY - side / 2, width: side, height: side)
        drawAvatar(in: avatar, alpha: alpha)

        if urgent {
            let dot = NSRect(x: avatar.maxX - 18, y: avatar.maxY - 18, width: 10, height: 10)
            NSColor(calibratedRed: 1, green: 0.45, blue: 0.28, alpha: alpha).setFill()
            NSBezierPath(ovalIn: dot).fill()
            NSColor(calibratedWhite: 0.055, alpha: alpha).setStroke()
            let ring = NSBezierPath(ovalIn: dot.insetBy(dx: -1.5, dy: -1.5))
            ring.lineWidth = 2
            ring.stroke()
        }

        let x = avatar.maxX + 16
        let textWidth = max(1, island.maxX - 18 - x)
        let titleRect = NSRect(x: x, y: island.maxY - 30, width: textWidth, height: 15)
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .bold),
            .foregroundColor: NSColor(calibratedRed: 1, green: 0.62, blue: 0.38, alpha: alpha),
            .kern: 1.2
        ]
        ("KIKO" as NSString).draw(in: titleRect, withAttributes: titleAttrs)

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 1.5
        paragraph.maximumLineHeight = 17
        let messageAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor(calibratedWhite: 0.97, alpha: alpha),
            .paragraphStyle: paragraph
        ]
        let messageRect = NSRect(x: x, y: island.minY + 13, width: textWidth,
                                 height: max(0, island.maxY - 38 - (island.minY + 13)))
        (message as NSString).draw(with: messageRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                   attributes: messageAttrs)
    }

    /// The clicked notch card: a bigger Kiko, her live stats, and feed buttons.
    private func drawPanel(in island: NSRect, alpha: CGFloat) {
        guard panelOpen, alpha > 0.01 else { return }

        // A faint hard outline separates the card from the fullscreen app.
        let outline = islandPath(island)
        NSColor(calibratedWhite: 1, alpha: 0.10 * alpha).setStroke()
        outline.lineWidth = 1
        outline.stroke()

        // Bigger Kiko on the left, eating while a feed is playing out.
        let sprite = panelSprite()
        let bigH = max(40, min(112, island.height - 38))
        let bigW = bigH * sprite.units.width / max(0.1, sprite.units.height)
        var bigRect = NSRect(x: island.minX + 18, y: island.minY + 16, width: bigW, height: bigH)
        if feedingKind == nil || time >= feedingUntil {
            bigRect.origin.y += CGFloat(sin(time * 1.6)) * 1.0
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.imageInterpolation = .high
        sprite.image.draw(in: bigRect, from: .zero, operation: .sourceOver, fraction: alpha)
        NSGraphicsContext.restoreGraphicsState()
        bigKikoRect = bigRect

        // Divider between Kiko and her stats.
        let dividerX = island.minX + 150
        let divider = NSBezierPath()
        divider.move(to: NSPoint(x: dividerX, y: island.minY + 18))
        divider.line(to: NSPoint(x: dividerX, y: island.maxY - 18))
        NSColor(calibratedWhite: 1, alpha: 0.10 * alpha).setStroke()
        divider.lineWidth = 1
        divider.stroke()

        let stats = statsProvider?() ?? Stats()
        let contentX = panelContentX(in: island)
        let contentW = panelContentWidth(in: island)

        // Bottom row, in both layouts: feed buttons on the left, timer presets on the right.
        drawFeedButton(title: "🍎 Apple", rect: appleButtonRect(in: island), alpha: alpha)
        drawFeedButton(title: "🎋 Bamboo", rect: bambooButtonRect(in: island), alpha: alpha)
        let running = focusProvider?().running ?? false
        let chipTitles = focusActive ? [running ? "⏸" : "▶", "Stop", "+5m"] : ["5m", "15m", "25m"]
        for (i, r) in timerChipRects(in: island).enumerated() {
            drawChip(chipTitles[i], rect: r, alpha: alpha, warn: focusActive && i == 1)
        }

        if songShown, let t = track {
            drawSong(t, x: contentX, width: contentW, island: island, alpha: alpha)
            return
        }

        // Greeting and the time, with a settings button at the top right.
        let feedingLine: String? = {
            if let kind = feedingKind, time < feedingUntil { return kind == .apple ? "crunch crunch 🍎" : "nom nom 🎋" }
            if time < panelNoteUntil { return "thank you ♥" }
            return nil
        }()
        (greeting() as NSString).draw(at: NSPoint(x: contentX, y: island.maxY - 32), withAttributes: [
            .font: NSFont.systemFont(ofSize: 15, weight: .bold),
            .foregroundColor: NSColor(calibratedWhite: 0.97, alpha: alpha)])
        let sub = feedingLine ?? Self.dateLine.string(from: Date())
        (sub as NSString).draw(at: NSPoint(x: contentX, y: island.maxY - 49), withAttributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: feedingLine != nil ? NSColor(calibratedRed: 1, green: 0.62, blue: 0.38, alpha: alpha)
                                                 : NSColor(calibratedWhite: 0.6, alpha: alpha)])
        drawGear(in: gearRect(in: island), alpha: alpha)
        drawDanceButton(in: danceButtonRect(in: island), alpha: alpha)

        // Three tiles: next event, weather, battery.
        let info = infoProvider?() ?? NotchBar.Info()
        let tiles = tileRects(in: island)
        let event = eventTile(info)
        drawTile(label: event.0, value: event.1, accent: event.2, rect: tiles[0], alpha: alpha)
        if let w = info.weather {
            drawTile(label: (info.place ?? "Weather").uppercased(), value: w, accent: false, rect: tiles[1], alpha: alpha)
        } else {
            drawTile(label: "WEATHER", value: "Set city ›", accent: true, rect: tiles[1], alpha: alpha)
        }
        if let b = info.battery {
            drawTile(label: "BATTERY", value: b, accent: false, rect: tiles[2], alpha: alpha)
        } else {
            drawTile(label: "TODAY", value: "🐾 \(stats.today.steps)", accent: false, rect: tiles[2], alpha: alpha)
        }
    }

    private static let dateLine: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE d MMM · HH:mm"
        return f
    }()

    private func greeting() -> String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<12: return "Good morning ☀️"
        case 12..<17: return "Good afternoon 🎋"
        case 17..<22: return "Good evening 🌙"
        default: return "Sleepy night 💤"
        }
    }

    /// A tile that isn't set up opens the settings page that sets it up.
    private func tileSettingsTab(_ i: Int) -> String? {
        let info = infoProvider?() ?? NotchBar.Info()
        if i == 0 && !info.calendarOn { return "notch" }
        if i == 1 && info.weather == nil { return "effects" }
        return nil
    }

    /// (label, value, accent) for the calendar tile.
    private func eventTile(_ info: NotchBar.Info) -> (String, String, Bool) {
        guard info.calendarOn else { return ("CALENDAR", "Set up ›", true) }
        guard let e = nextEvent else { return ("CALENDAR", "Nothing soon", false) }
        let mins = Int(ceil(e.start.timeIntervalSinceNow / 60))
        let when: String
        if e.start <= Date() { when = "NOW" }
        else if mins <= 60 { when = "IN \(mins)M" }
        else { when = Self.timeOnly.string(from: e.start) }
        return ("NEXT · \(when)", e.title, false)
    }

    private static let timeOnly: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        return f
    }()

    private func tileRects(in island: NSRect) -> [NSRect] {
        let x = panelContentX(in: island), w = panelContentWidth(in: island)
        let gap: CGFloat = 8, tw = (w - gap * 2) / 3
        return (0..<3).map { NSRect(x: x + CGFloat($0) * (tw + gap), y: island.minY + 48, width: tw, height: 54) }
    }

    private func gearRect(in island: NSRect) -> NSRect {
        NSRect(x: island.maxX - 18 - 26, y: island.maxY - 16 - 26, width: 26, height: 26)
    }

    private func drawTile(label: String, value: String, accent: Bool, rect: NSRect, alpha: CGFloat) {
        let hovered = accent && (mouseInView().map { rect.contains($0) } ?? false)
        NSColor(calibratedWhite: 1, alpha: (hovered ? 0.14 : 0.08) * alpha).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        (label as NSString).draw(in: NSRect(x: rect.minX + 9, y: rect.maxY - 20, width: rect.width - 14, height: 12), withAttributes: [
            .font: NSFont.systemFont(ofSize: 8.5, weight: .bold),
            .foregroundColor: NSColor(calibratedWhite: 0.55, alpha: alpha),
            .kern: 0.6, .paragraphStyle: para])
        (value as NSString).draw(in: NSRect(x: rect.minX + 9, y: rect.minY + 9, width: rect.width - 14, height: 18), withAttributes: [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
            .foregroundColor: accent ? NSColor(calibratedRed: 1, green: 0.62, blue: 0.38, alpha: alpha)
                                     : NSColor(calibratedWhite: 0.96, alpha: alpha),
            .paragraphStyle: para])
    }

    private func danceButtonRect(in island: NSRect) -> NSRect {
        gearRect(in: island).offsetBy(dx: -32, dy: 0)
    }

    /// ♪ button: Kiko dances (here and on the desktop) even with no music; press again to stop.
    private func drawDanceButton(in r: NSRect, alpha: CGFloat) {
        let hovered = mouseInView().map { r.contains($0) } ?? false
        (manualDancing ? NSColor(calibratedRed: 1, green: 0.62, blue: 0.38, alpha: (hovered ? 0.85 : 0.7) * alpha)
                       : NSColor(calibratedWhite: 1, alpha: (hovered ? 0.2 : 0.1) * alpha)).setFill()
        NSBezierPath(ovalIn: r).fill()
        if let img = NSImage(systemSymbolName: manualDancing ? "stop.fill" : "music.note", accessibilityDescription: "Dance") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .bold)
                .applying(.init(paletteColors: [NSColor(calibratedWhite: 0.97, alpha: alpha)]))
            let g = img.withSymbolConfiguration(cfg) ?? img
            let s = g.size
            g.draw(in: NSRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2, width: s.width, height: s.height))
        }
    }

    private func drawGear(in r: NSRect, alpha: CGFloat) {
        let hovered = mouseInView().map { r.contains($0) } ?? false
        NSColor(calibratedWhite: 1, alpha: (hovered ? 0.2 : 0.1) * alpha).setFill()
        NSBezierPath(ovalIn: r).fill()
        if let img = NSImage(systemSymbolName: "gearshape.fill", accessibilityDescription: "Notch settings") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
                .applying(.init(paletteColors: [NSColor(calibratedWhite: 0.95, alpha: alpha)]))
            let g = img.withSymbolConfiguration(cfg) ?? img
            let s = g.size
            g.draw(in: NSRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2, width: s.width, height: s.height))
        }
    }

    /// Now Playing in the card: artwork, title and artist, progress, and controls.
    private func drawSong(_ t: NowPlaying.Track, x: CGFloat, width: CGFloat, island: NSRect, alpha: CGFloat) {
        let art = NSRect(x: x, y: island.maxY - 18 - 48, width: 48, height: 48)
        drawArtwork(t.artwork, in: art, radius: 10, alpha: alpha)

        let tx = art.maxX + 10, tw = max(10, x + width - tx)
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        (t.title as NSString).draw(in: NSRect(x: tx, y: art.maxY - 18, width: tw, height: 17), withAttributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .bold),
            .foregroundColor: NSColor(calibratedWhite: 0.97, alpha: alpha), .paragraphStyle: para])
        let sub = t.artist.isEmpty ? t.album : t.artist
        (sub as NSString).draw(in: NSRect(x: tx, y: art.maxY - 35, width: tw, height: 15), withAttributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor(calibratedWhite: 0.65, alpha: alpha), .paragraphStyle: para])
        if !songPlaying {
            ("paused" as NSString).draw(at: NSPoint(x: tx, y: art.minY), withAttributes: [
                .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
                .foregroundColor: NSColor(calibratedRed: 1, green: 0.62, blue: 0.38, alpha: alpha)])
        }

        // Progress bar with times.
        let barY = art.minY - 14
        let bar = NSRect(x: x, y: barY, width: width, height: 4)
        NSColor(calibratedWhite: 1, alpha: 0.14 * alpha).setFill()
        NSBezierPath(roundedRect: bar, xRadius: 2, yRadius: 2).fill()
        if t.duration > 0 {
            let frac = CGFloat(min(1, max(0, t.position / t.duration)))
            NSColor(calibratedRed: 1, green: 0.62, blue: 0.38, alpha: alpha).setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: barY, width: max(4, width * frac), height: 4),
                         xRadius: 2, yRadius: 2).fill()
            let small: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium),
                .foregroundColor: NSColor(calibratedWhite: 0.55, alpha: alpha)]
            let left = clock(t.position) as NSString, right = ("-" + clock(max(0, t.duration - t.position))) as NSString
            left.draw(at: NSPoint(x: x, y: barY - 13), withAttributes: small)
            right.draw(at: NSPoint(x: x + width - right.size(withAttributes: small).width, y: barY - 13), withAttributes: small)
        }

        for (i, r) in panelTransportRects(in: island).enumerated() {
            let hovered = mouseInView().map { r.contains($0) } ?? false
            NSColor(calibratedWhite: 1, alpha: (hovered ? 0.2 : 0.1) * alpha).setFill()
            NSBezierPath(ovalIn: r).fill()
            let glyph = i == 1 ? (songPlaying ? 1 : 3) : (i == 0 ? 0 : 2)
            drawTransportGlyph(glyph, center: NSPoint(x: r.midX, y: r.midY),
                               color: NSColor(calibratedWhite: 1, alpha: 0.95 * alpha))
        }
    }

    private func clock(_ secs: Double) -> String {
        let s = Int(max(0, secs.isFinite ? secs : 0))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func drawArtwork(_ image: NSImage?, in r: NSRect, radius: CGFloat, alpha: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).addClip()
        if let img = image {
            NSGraphicsContext.current?.imageInterpolation = .high
            img.draw(in: r, from: .zero, operation: .sourceOver, fraction: alpha)
        } else {
            NSColor(calibratedRed: 1, green: 0.62, blue: 0.38, alpha: 0.25 * alpha).setFill()
            r.fill()
            ("♪" as NSString).draw(at: NSPoint(x: r.midX - 6, y: r.midY - 9), withAttributes: [
                .font: NSFont.systemFont(ofSize: 16, weight: .bold),
                .foregroundColor: NSColor(calibratedWhite: 1, alpha: 0.8 * alpha)])
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    /// The left and right wings beside the notch.
    private func drawWing(_ w: Wing, island: NSRect, alpha: CGFloat) {
        guard alpha > 0.01, island.height > 12 else { return }
        let notchW = min(hardwareNotch?.width ?? 150, island.width - 20)
        let wingW = max(10, (island.width - notchW) / 2)
        let leftC = NSPoint(x: island.minX + wingW / 2 + 2, y: island.midY)
        let rightC = NSPoint(x: island.maxX - wingW / 2 - 2, y: island.midY)
        let side = min(22, island.height - 8)

        switch w {
        case .music:
            // Left wing: poster.
            let artSide = min(side, 17)
            let art = NSRect(x: island.minX + 5, y: island.midY - artSide / 2, width: artSide, height: artSide)
            drawArtwork(track?.artwork, in: art, radius: 6, alpha: alpha)
            // Then the song's time, ticking along.
            if let t = track, t.duration > 0 {
                let text = clock(t.position) as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: Self.timeFont, .foregroundColor: NSColor(calibratedWhite: music ? 0.95 : 0.6, alpha: alpha)]
                let size = text.size(withAttributes: attrs)
                let maxX = island.minX + wingW - 2
                text.draw(at: NSPoint(x: max(art.maxX + 2, min(art.maxX + 3, maxX - size.width)), y: island.midY - size.height / 2), withAttributes: attrs)
            }

            // Right wing: Kiko dances her way back and forth across it (sits while paused).
            let floorMin = island.maxX - wingW + 2, floorMax = island.maxX - 4
            let wingBeat = Int(time * 1.55 * paceNow)
            let sprite: Sprite = music ? Sprites.get(Sprites.danceFrame(beat: wingBeat)) : (isBlinking() ? sitBlink : sit)
            let h = island.height - 5
            let wpx = h * sprite.units.width / max(0.1, sprite.units.height)
            var x = (floorMin + floorMax) / 2
            var faceLeft = false
            if music, floorMax - floorMin > wpx + 4 {
                let span = (floorMax - floorMin - wpx) / 2
                let phase = time * 0.55 * paceNow
                x += CGFloat(sin(phase)) * span
                faceLeft = cos(phase) < 0          // facing the way she's travelling
                if Sprites.danceMove(beat: wingBeat) == "moonwalk" { faceLeft.toggle() }   // moonwalk glides backwards
            }
            let r = NSRect(x: x - wpx / 2, y: island.minY + 2, width: wpx, height: h)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.imageInterpolation = .high
            if faceLeft {
                let t = NSAffineTransform()
                t.translateX(by: r.midX, yBy: 0)
                t.scaleX(by: -1, yBy: 1)
                t.translateX(by: -r.midX, yBy: 0)
                t.concat()
            }
            sprite.image.draw(in: r, from: .zero, operation: .sourceOver, fraction: alpha)
            NSGraphicsContext.restoreGraphicsState()
            wingKikoPoint = music ? NSPoint(x: r.midX, y: r.maxY - 4) : nil
        case .timer:
            guard let f = focusProvider?() else { return }
            let r: CGFloat = side / 2 - 1
            NSColor(calibratedWhite: 1, alpha: 0.18 * alpha).setStroke()
            let ring = NSBezierPath(ovalIn: NSRect(x: leftC.x - r, y: leftC.y - r, width: r * 2, height: r * 2))
            ring.lineWidth = 2.5
            ring.stroke()
            let frac = f.total > 0 ? min(1, max(0, 1 - f.remaining / f.total)) : 0
            if frac > 0.003 {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: leftC, radius: r, startAngle: 90, endAngle: 90 - 360 * frac, clockwise: true)
                NSColor(calibratedRed: 1, green: 0.72, blue: 0.35, alpha: alpha).setStroke()
                arc.lineWidth = 2.5
                arc.lineCapStyle = .round
                arc.stroke()
            }
            let secs = Int(ceil(f.remaining))
            drawWingText(secs >= 600 ? "\(secs / 60)m" : String(format: "%d:%02d", secs / 60, secs % 60),
                         at: rightC, dim: !f.running, alpha: alpha)
        case .event(let mins):
            if let e = nextEvent {
                e.color.withAlphaComponent(alpha).setFill()
                NSBezierPath(ovalIn: NSRect(x: leftC.x - 4.5, y: leftC.y - 4.5, width: 9, height: 9)).fill()
            }
            drawWingText(mins <= 0 ? "now" : (mins >= 60 ? "\(mins / 60)h" : "\(mins)m"), at: rightC, dim: false, alpha: alpha)
        }
    }

    private func updateSparks(_ dt: CFTimeInterval) {
        for i in sparks.indices {
            sparks[i].life -= dt
            sparks[i].p.x += sparks[i].v.dx * CGFloat(dt)
            sparks[i].p.y += sparks[i].v.dy * CGFloat(dt)
        }
        sparks.removeAll { $0.life <= 0 }
        guard music, !KikoMovement.reduceMotion, time >= nextSparkAt else { return }
        let inCard = panelOpen && expanded > 0.5
        let from: CGPoint?
        if inCard, let r = bigKikoRect {
            from = CGPoint(x: r.midX + .random(in: -r.width * 0.5...r.width * 0.5), y: r.minY + r.height * .random(in: 0.45...0.9))
        } else if !inCard, case .music? = wing, let p = wingKikoPoint {
            from = CGPoint(x: p.x + .random(in: -6...6), y: p.y - 6)
        } else {
            from = nil
        }
        guard let start = from else { return }
        nextSparkAt = time + (inCard ? 0.16 : 0.32) / paceNow
        let warm: [NSColor] = [NSColor(calibratedRed: 1, green: 0.62, blue: 0.38, alpha: 1),
                               NSColor(calibratedRed: 1, green: 0.82, blue: 0.4, alpha: 1),
                               NSColor(calibratedRed: 1, green: 0.55, blue: 0.7, alpha: 1)]
        let glyph = ["♪", "♫", "✦", "♪", "✧"].randomElement()!
        let big = inCard ? CGFloat.random(in: 11...16) : CGFloat.random(in: 8...10)
        let life = inCard ? Double.random(in: 1.2...1.8) : Double.random(in: 0.7...1.0)
        sparks.append(Spark(p: start, v: CGVector(dx: .random(in: -10...10), dy: inCard ? .random(in: 22...38) : .random(in: 14...22)),
                            life: life, maxLife: life, glyph: glyph, color: warm.randomElement()!, size: big))
        if sparks.count > 40 { sparks.removeFirst(sparks.count - 40) }
    }

    private func drawSparks(in island: NSRect) {
        guard !sparks.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        islandPath(island).addClip()
        for s in sparks {
            let k = s.life / s.maxLife
            let a = CGFloat(min(1, k * 2.2) * min(1, (1 - k) * 6))        // quick fade in, slow fade out
            (s.glyph as NSString).draw(at: s.p, withAttributes: [
                .font: NSFont.systemFont(ofSize: s.size, weight: .bold),
                .foregroundColor: s.color.withAlphaComponent(a)])
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawWingText(_ text: String, at c: NSPoint, dim: Bool, alpha: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: NSColor(calibratedWhite: dim ? 0.6 : 0.95, alpha: alpha)]
        let size = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(at: NSPoint(x: c.x - size.width / 2, y: c.y - size.height / 2), withAttributes: attrs)
    }

    /// Album art at the left of the small island while a song plays.
    private func drawArtworkThumb(in island: NSRect, alpha: CGFloat) {
        let side = min(24, island.height - 14)
        guard side > 8 else { return }
        drawArtwork(track?.artwork, in: NSRect(x: island.minX + 12, y: island.midY - side / 2, width: side, height: side),
                    radius: 6, alpha: alpha)
    }

    /// "Standup · 12m" at the right of the small island when an event is coming up.
    private func drawEventChip(minutes: Int, in island: NSRect, alpha: CGFloat) {
        guard let e = nextEvent, island.height > 20 else { return }
        let when = minutes <= 0 ? "now" : "\(minutes)m"
        var title = e.title
        if title.count > 14 { title = String(title.prefix(13)) + "…" }
        let text = "\(title) · \(when)" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: NSColor(calibratedWhite: 0.92, alpha: alpha)]
        let size = text.size(withAttributes: attrs)
        let x = island.maxX - 14 - size.width
        let dot = NSRect(x: x - 11, y: island.midY - 3.5, width: 7, height: 7)
        e.color.withAlphaComponent(alpha).setFill()
        NSBezierPath(ovalIn: dot).fill()
        text.draw(at: NSPoint(x: x, y: island.midY - size.height / 2), withAttributes: attrs)
    }

    /// A dark chip button (timer presets).
    private func drawChip(_ title: String, rect: NSRect, alpha: CGFloat, warn: Bool = false) {
        let hovered = mouseInView().map { rect.contains($0) } ?? false
        let path = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
        (warn ? NSColor(calibratedRed: 1, green: 0.42, blue: 0.35, alpha: (hovered ? 0.45 : 0.3) * alpha)
              : NSColor(calibratedWhite: 1, alpha: (hovered ? 0.22 : 0.12) * alpha)).setFill()
        path.fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: NSColor(calibratedWhite: 0.95, alpha: alpha)]
        let size = (title as NSString).size(withAttributes: attrs)
        (title as NSString).draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attrs)
    }

    private func panelSprite() -> Sprite {
        if let kind = feedingKind, time < feedingUntil {
            let elapsed = max(0, time - feedingStartedAt)
            if kind == .apple {
                return Int(elapsed * 1.25) % 2 == 0 ? apple1 : apple2
            }
            if feedingUntil - time < 1.0 { return eatEmpty }
            return Int(elapsed * 1.6) % 2 == 0 ? eatSprite : eatSprite2
        }
        if music && !meeting {
            let beat = Int(time * 1.55 * paceNow)
            return Sprites.get(Sprites.danceFrame(beat: beat))
        }
        // A hello wave as the card opens, then her full 20-frame idle routine.
        let sinceOpen = time - panelOpenedAt
        if sinceOpen < 1.8 {
            return waveFrames[min(waveFrames.count - 1, Int(sinceOpen * 3.4 * paceNow) % waveFrames.count)]
        }
        let total = Self.idle20Loop.reduce(0) { $0 + $1.1 }
        var t = (sinceOpen * paceNow).truncatingRemainder(dividingBy: total)
        for (frame, dur) in Self.idle20Loop {
            if t < dur { return idle20Frames[frame - 1] }
            t -= dur
        }
        return idle20Frames[0]
    }

    private func drawStatBar(label: String, value: Double, color: NSColor,
                             x: CGFloat, y: CGFloat, width: CGFloat, alpha: CGFloat) {
        let pct = Int(min(100, max(0, value * 100)))
        let text = "\(label) \(pct)%"
        (text as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: NSColor(calibratedWhite: 0.88, alpha: alpha)
        ])
        let barX = x + 104
        let barW = max(20, width - 104)
        let barRect = NSRect(x: barX, y: y + 2, width: barW, height: 7)
        NSColor(calibratedWhite: 1, alpha: 0.12 * alpha).setFill()
        NSBezierPath(roundedRect: barRect, xRadius: 3.5, yRadius: 3.5).fill()
        let fillW = barW * CGFloat(min(1, max(0, value)))
        if fillW > 0.5 {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: barX, y: y + 2, width: fillW, height: 7),
                         xRadius: 3.5, yRadius: 3.5).fill()
        }
    }

    private func drawFeedButton(title: String, rect: NSRect, alpha: CGFloat) {
        let hovered = mouseInView().map { rect.contains($0) } ?? false
        let path = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
        NSColor(red: 1, green: hovered ? 0.93 : 0.97, blue: hovered ? 0.82 : 0.90,
                alpha: alpha).setFill()
        path.fill()
        NSColor(red: 0.27, green: 0.16, blue: 0.11, alpha: 0.35 * alpha).setStroke()
        path.lineWidth = 1
        path.stroke()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor(red: 0.27, green: 0.16, blue: 0.11, alpha: alpha)
        ]
        let size = (title as NSString).size(withAttributes: attrs)
        (title as NSString).draw(at: NSPoint(x: rect.midX - size.width / 2,
                                             y: rect.midY - size.height / 2),
                                 withAttributes: attrs)
    }

    private func drawAvatar(in rect: NSRect, alpha: CGFloat) {
        let image = face.image
        let crop = NSRect(x: 0, y: image.size.height * 0.02, width: image.size.width,
                          height: image.size.height * 0.96)
        let scale = max(rect.width / crop.width, rect.height / crop.height)
        let drawn = NSSize(width: crop.width * scale, height: crop.height * scale)
        let target = NSRect(x: rect.midX - drawn.width / 2, y: rect.midY - drawn.height / 2,
                            width: drawn.width, height: drawn.height)

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16).addClip()
        image.draw(in: target, from: crop, operation: .sourceOver, fraction: alpha)
        NSGraphicsContext.restoreGraphicsState()
    }
}
