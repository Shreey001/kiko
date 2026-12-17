import AppKit
import SwiftUI
import AVFoundation

/// Kiko's Settings (⌘,): a standard Mac settings window with four tabs.
/// Everything that used to live in the long Settings submenu is here.
/// Which Settings tab is showing, so other parts of Kiko can open a specific one.
final class SettingsModel: ObservableObject {
    @Published var tab: SettingsTab = .general
}

final class SettingsWindow: NSWindow {
    private let model = SettingsModel()

    init(pet: Pet, onShowWelcome: @escaping () -> Void) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 680, height: 540),
                   styleMask: [.titled, .closable, .miniaturizable],
                   backing: .buffered, defer: false)
        title = "Kiko Settings"
        kikoWindowBehaviour()
        let host = NSHostingView(rootView: KikoSettingsView(pet: pet, onShowWelcome: onShowWelcome, model: model))
        host.sizingOptions = []
        contentView = host
    }

    /// Esc closes the window, like ⌘W and the close button.
    override func cancelOperation(_ sender: Any?) { performClose(nil) }

    func present(tab: SettingsTab? = nil) {
        if let tab = tab { model.tab = tab }
        NSApp.activate(ignoringOtherApps: true)
        if !isVisible { center() }
        makeKeyAndOrderFront(nil)
    }
}

enum SettingsTab: String, CaseIterable {
    case general = "General", behaviour = "Behaviour", movement = "Movement", notch = "Notch", effects = "Effects", alerts = "Agents", notifications = "Notifications", sound = "Sound"

    var art: String {
        switch self {
        case .general: return "icon_settings"
        case .behaviour: return "icon_steps"
        case .movement: return "icon_comehere"
        case .notch: return "icon_dance"
        case .effects: return "icon_effects"
        case .alerts: return "icon_alerts"
        case .notifications: return "icon_notifications"
        case .sound: return "icon_sound"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .behaviour: return "pawprint"
        case .movement: return "figure.walk"
        case .notch: return "capsule.fill"
        case .effects: return "sparkles"
        case .alerts: return "sparkles.rectangle.stack"
        case .notifications: return "bell.badge"
        case .sound: return "speaker.wave.2.fill"
        }
    }
}

private struct KikoSettingsView: View {
    let pet: Pet
    let onShowWelcome: () -> Void
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            // A toolbar of painted icons, like classic Mac preferences.
            HStack(spacing: 4) {
                ForEach(SettingsTab.allCases, id: \.self) { t in
                    Button { model.tab = t } label: {
                        VStack(spacing: 4) {
                            KikoArt(name: t.art, size: 30, fallback: t.symbol)
                            Text(t.rawValue).font(.system(size: 11, weight: model.tab == t ? .semibold : .regular))
                                .foregroundColor(model.tab == t ? .primary : .secondary)
                        }
                        .frame(width: 80, height: 58)
                        .background(RoundedRectangle(cornerRadius: 8).fill(model.tab == t ? Color.primary.opacity(0.08) : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8)
            Divider()
            Group {
                switch model.tab {
                case .general: GeneralTab(pet: pet, onShowWelcome: onShowWelcome)
                case .behaviour: BehaviourTab(pet: pet)
                case .movement: MovementTab()
                case .notch: NotchTab(pet: pet)
                case .effects: EffectsTab(pet: pet)
                case .alerts: AgentsTab(pet: pet)
                case .notifications: NotificationsTab(pet: pet)
                case .sound: SoundTab(pet: pet)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 680, height: 540)
        .tint(.kikoTerracotta)
    }
}

/// A row title with a one-line explanation under it.
private struct RowLabel: View {
    let title: String
    let hint: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(hint).font(.caption).foregroundColor(.secondary)
        }
    }
}

// MARK: General

private struct GeneralTab: View {
    let pet: Pet
    let onShowWelcome: () -> Void
    @State private var size: CGFloat
    @State private var pace: Double
    @State private var launch: Bool

    init(pet: Pet, onShowWelcome: @escaping () -> Void) {
        self.pet = pet
        self.onShowWelcome = onShowWelcome
        let current = pet.unit
        _size = State(initialValue: KikoPrefs.sizes.min { abs($0.1 - current) < abs($1.1 - current) }?.1 ?? 130)
        let m = KikoPace.multiplier
        _pace = State(initialValue: KikoPace.values.min { abs($0.1 - m) < abs($1.1 - m) }?.1 ?? 1)
        _launch = State(initialValue: KikoPrefs.launchAtLogin)
    }

    var body: some View {
        Form {
            Section {
                Picker("Size", selection: $size) {
                    ForEach(KikoPrefs.sizes, id: \.1) { Text($0.0).tag($0.1) }
                }
                .onChange(of: size) { KikoPrefs.setSize(pet, $0) }
                Picker("Animation pace", selection: $pace) {
                    ForEach(KikoPace.values, id: \.1) { Text($0.0).tag($0.1) }
                }
                .pickerStyle(.segmented)
                .onChange(of: pace) { KikoPace.set($0) }
            }
            Section {
                Toggle(isOn: $launch) {
                    RowLabel(title: "Open Kiko when you log in",
                             hint: "Works once Kiko.app is in your Applications folder.")
                }
                .onChange(of: launch) { on in
                    let result = KikoPrefs.setLaunchAtLogin(on)
                    if result != on { launch = result }
                }
            }
            Section {
                HStack {
                    Button("Show welcome guide", action: onShowWelcome)
                    Spacer()
                    Button("Help real red pandas") { NSWorkspace.shared.open(Facts.helpURL) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Behaviour

private struct BehaviourTab: View {
    let pet: Pet
    @State private var wander: Bool
    @State private var stay: Bool
    @State private var windows: Bool
    @State private var music: Bool

    init(pet: Pet) {
        self.pet = pet
        _wander = State(initialValue: pet.wander)
        _stay = State(initialValue: pet.stayIdle)
        _windows = State(initialValue: pet.windowAdventures)
        _music = State(initialValue: pet.musicDances)
    }

    var body: some View {
        Form {
            Section("Getting around") {
                Toggle(isOn: $wander) {
                    RowLabel(title: "Wander on her own", hint: "Walks, explores and naps around your screen.")
                }
                .onChange(of: wander) { KikoPrefs.setWander(pet, $0) }
                Toggle(isOn: $stay) {
                    RowLabel(title: "Stay where I put her", hint: "She sits wherever you drop her and just reacts.")
                }
                .onChange(of: stay) { KikoPrefs.setStayIdle(pet, $0) }
                Toggle(isOn: $windows) {
                    RowLabel(title: "Climb on my windows", hint: "Sits, peeks and hangs from window edges.")
                }
                .onChange(of: windows) { KikoPrefs.setWindows(pet, $0) }
            }
            Section("Music") {
                Toggle(isOn: $music) {
                    RowLabel(title: "Dance when music plays", hint: "Grooves along with little floating notes.")
                }
                .onChange(of: music) { KikoPrefs.setMusic(pet, $0) }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Movement

private struct MovementTab: View {
    @State private var energy = KikoMovement.energy
    @State private var windows = KikoMovement.windowVisits
    @State private var chat = KikoMovement.chat
    @State private var bedtime = KikoMovement.bedtime
    @State private var reduce = KikoMovement.reduceMotionSetting
    @State private var allowed: [KikoMovement.Behaviour: Bool] =
        Dictionary(uniqueKeysWithValues: KikoMovement.Behaviour.allCases.map { ($0, KikoMovement.allows($0)) })

    var body: some View {
        Form {
            Section("Personality") {
                Picker(selection: $energy) {
                    ForEach(KikoMovement.energyLevels, id: \.1) { Text($0.0).tag($0.1) }
                } label: {
                    RowLabel(title: "Energy", hint: "How often she runs, plays and explores.")
                }
                .pickerStyle(.segmented)
                .onChange(of: energy) { KikoMovement.setEnergy($0) }

                Picker(selection: $windows) {
                    ForEach(KikoMovement.windowLevels, id: \.1) { Text($0.0).tag($0.1) }
                } label: {
                    RowLabel(title: "Window visits", hint: "Turn them off completely in Behaviour.")
                }
                .pickerStyle(.segmented)
                .onChange(of: windows) { KikoMovement.setWindowVisits($0) }

                Picker(selection: $chat) {
                    ForEach(KikoMovement.chatLevels, id: \.1) { Text($0.0).tag($0.1) }
                } label: {
                    RowLabel(title: "Chattiness", hint: "Her little speech bubbles. Alerts always show.")
                }
                .pickerStyle(.segmented)
                .onChange(of: chat) { KikoMovement.setChat($0) }

                Picker(selection: $bedtime) {
                    ForEach(KikoMovement.bedtimes, id: \.1) { Text($0.0).tag($0.1) }
                } label: {
                    RowLabel(title: "Bedtime", hint: "When she gets drowsy and naps more.")
                }
                .pickerStyle(.segmented)
                .onChange(of: bedtime) { KikoMovement.setBedtime($0) }
            }
            Section("Things she does on her own") {
                ForEach(KikoMovement.Behaviour.allCases, id: \.self) { b in
                    Toggle(isOn: Binding(
                        get: { allowed[b] ?? true },
                        set: { allowed[b] = $0; KikoMovement.set(b, $0) })) {
                        RowLabel(title: b.title, hint: b.hint)
                    }
                }
            }
            Section("Motion") {
                Toggle(isOn: $reduce) {
                    RowLabel(title: "Reduce motion",
                             hint: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                                ? "Already on, because your Mac has Reduce motion turned on."
                                : "Less wobble and bounce. Also follows your Mac's Accessibility setting.")
                }
                .onChange(of: reduce) { KikoMovement.setReduceMotion($0) }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Notch

private struct NotchTab: View {
    let pet: Pet
    @State private var mode = KikoNotch.mode
    @State private var hover = KikoNotch.hoverToOpen
    @State private var nowPlaying = KikoNotch.nowPlaying
    @State private var calendar = KikoNotch.calendar && KikoCalendar.authorized
    @State private var calendarNote = ""
    @State private var power = KikoNotch.alertPower
    @State private var bluetooth = KikoNotch.alertBluetooth
    @State private var network = KikoNotch.alertNetwork

    var body: some View {
        Form {
            Section {
                Picker(selection: $mode) {
                    ForEach(KikoNotch.Mode.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    RowLabel(title: "Show the island", hint: mode == .always
                             ? "Sits flush with your notch and opens up for music, timers, events and alerts."
                             : mode == .fullScreen ? "Only while an app is full screen; mini Kiko lives there."
                             : "No island at the top of the screen.")
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { KikoNotch.mode = $0; pet.applyNotchSettings() }
                Toggle(isOn: $hover) {
                    RowLabel(title: "Open when you hover", hint: "Rest the pointer on the island to see her card.")
                }
                .onChange(of: hover) { KikoNotch.hoverToOpen = $0; pet.applyNotchSettings() }
            }
            Section("Live activities") {
                Toggle(isOn: $nowPlaying) {
                    RowLabel(title: "Now Playing", hint: "Song, artwork and controls for any app, browsers too. Kiko dances along.")
                }
                .onChange(of: nowPlaying) { KikoNotch.nowPlaying = $0; pet.applyNotchSettings() }
                Toggle(isOn: $calendar) {
                    RowLabel(title: "Next event", hint: calendarNote.isEmpty
                             ? "Shows what's coming up and gives you a heads-up 5 minutes before."
                             : calendarNote)
                }
                .onChange(of: calendar) { on in
                    guard on else { KikoNotch.calendar = false; pet.applyNotchSettings(); return }
                    pet.calendar.requestAccess { ok in
                        KikoNotch.calendar = ok
                        if !ok {
                            calendar = false
                            calendarNote = "Kiko needs calendar access. Turn it on in System Settings → Privacy & Security → Calendars."
                        }
                        pet.applyNotchSettings()
                    }
                }
                HStack {
                    RowLabel(title: "Timers", hint: "5, 15 and 25 minute buttons are in her card.")
                    Spacer()
                }
            }
            Section("Alerts") {
                Toggle(isOn: $power) {
                    RowLabel(title: "Charging and battery", hint: "Plugged in, low battery, fully charged.")
                }
                .onChange(of: power) { KikoNotch.alertPower = $0; pet.applyNotchSettings() }
                Toggle(isOn: $bluetooth) {
                    RowLabel(title: "Headphones and Bluetooth", hint: "AirPods and other devices connecting. macOS will ask for Bluetooth access.")
                }
                .onChange(of: bluetooth) { KikoNotch.alertBluetooth = $0; pet.applyNotchSettings() }
                Toggle(isOn: $network) {
                    RowLabel(title: "Internet connection", hint: "When the internet drops and when it's back.")
                }
                .onChange(of: network) { KikoNotch.alertNetwork = $0; pet.applyNotchSettings() }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Effects

private struct EffectsTab: View {
    let pet: Pet
    @State private var snow: Bool
    @State private var festivals: Bool
    @State private var charge = KikoPrefs.chargeEffect
    @State private var city: String
    @State private var cityStatus: String

    init(pet: Pet) {
        self.pet = pet
        _snow = State(initialValue: pet.snowEnabled)
        _festivals = State(initialValue: pet.festivals)
        _city = State(initialValue: pet.weather.city ?? "")
        _cityStatus = State(initialValue: pet.weather.city.map { "Using the weather in \($0)." }
                            ?? "No city set, so no weather effects.")
    }

    var body: some View {
        Form {
            Section("Seasons") {
                Toggle(isOn: $snow) {
                    RowLabel(title: "Snow", hint: "Snowfall in winter and when it really snows where you are.")
                }
                .onChange(of: snow) { KikoPrefs.setSnow(pet, $0) }
                Toggle(isOn: $festivals) {
                    RowLabel(title: "Festive effects", hint: "Christmas, New Year, Red Panda Day and more.")
                }
                .onChange(of: festivals) { KikoPrefs.setFestivals(pet, $0) }
                Toggle(isOn: $charge) {
                    RowLabel(title: "Charging sparkle", hint: "A glow and a happy zap for one minute after you plug in your Mac.")
                }
                .onChange(of: charge) { KikoPrefs.setChargeEffect($0) }
            }
            Section("Weather") {
                HStack {
                    TextField("City", text: $city, prompt: Text("London"))
                        .onSubmit(saveCity)
                    Button("Save", action: saveCity)
                        .disabled(city.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Text(cityStatus).font(.caption).foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func saveCity() {
        let name = city.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        cityStatus = "Looking up \(name)…"
        pet.weather.setCity(name) { found in
            if let found = found {
                cityStatus = "Using the weather in \(found)."
                pet.wave()
            } else {
                cityStatus = "Couldn't find “\(name)”. Check the spelling, or try a bigger city nearby."
            }
        }
    }
}

// MARK: Agent alerts

// MARK: Agents

private struct AgentsTab: View {
    let pet: Pet
    @ObservedObject private var news = KikoNews.shared
    @State private var on = KikoUpdates.agentAlerts
    @State private var refresh = 0
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Kiko runs over when a coding agent finishes or needs your OK, and tells you what it did.")
                    Text("Connect adds Kiko's hook to the agent's settings (your old file is kept as a .kiko-backup). Sessions you start after that report to Kiko.")
                        .font(.caption).foregroundColor(.secondary)
                }
                .padding(.vertical, 2)
            }
            Section("Your agents") {
                ForEach(AgentKind.allCases) { a in
                    AgentRow(agent: a, refresh: refresh) { connected in toggle(a, connected) }
                }
                if let p = problem { Text(p).font(.caption).foregroundColor(.red) }
            }
            Section {
                Toggle(isOn: $on) {
                    RowLabel(title: "Session alerts", hint: "Comes over right away when a session finishes or needs you.")
                }
                .onChange(of: on) { KikoUpdates.agentAlerts = $0 }
                HStack {
                    RowLabel(title: "See what it looks like", hint: "Kiko walks over as if a session had just finished.")
                    Spacer()
                    Button("Show me") { pet.testAgentUpdate() }
                }
                HStack {
                    RowLabel(title: "Other tools", hint: "Anything can write a line to ~/.kiko/inbox, like done|tests passed.")
                    Spacer()
                    Button("Open folder") { NSWorkspace.shared.open(AgentInbox.folder) }
                }
            }
            Section("Recent") {
                let items = news.recent.filter { $0.fromAgent }
                if items.isEmpty { Text("Nothing yet.").foregroundColor(.secondary) }
                ForEach(Array(items.prefix(8))) { NewsRow(item: $0) }
            }
        }
        .formStyle(.grouped)
    }

    private func toggle(_ a: AgentKind, _ connected: Bool) {
        do {
            if connected { try AgentConnect.disconnect(a) } else { try AgentConnect.connect(a) }
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
        refresh += 1
    }
}

private struct AgentRow: View {
    let agent: AgentKind
    let refresh: Int
    let onToggle: (Bool) -> Void

    var body: some View {
        let installed = AgentConnect.isInstalled(agent)
        let connected = AgentConnect.isConnected(agent)
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(agent.rawValue)
                    Text(connected ? "Connected" : (installed ? "Not connected" : "Not on this Mac"))
                        .font(.caption).foregroundColor(connected ? .green : .secondary)
                }
                Text(agent.blurb).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Button(connected ? "Disconnect" : "Connect") { onToggle(connected) }
                .disabled(!installed && !connected)
        }
    }
}

private struct NewsRow: View {
    let item: NewsItem
    var body: some View {
        HStack(alignment: .top) {
            Text(item.needsYou ? "Needs you" : (item.fromAgent ? "Finished" : item.source))
                .font(.caption).foregroundColor(.secondary).frame(width: 78, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(item.short).font(.caption).foregroundColor(.secondary).lineLimit(2)
            }
            Spacer()
            Text(item.date, style: .time).font(.caption).foregroundColor(.secondary)
        }
    }

    private var title: String {
        guard let d = item.detail else { return item.source }
        return item.fromAgent ? "\(item.source) · \(d)" : d
    }
}

// MARK: Notifications

private struct NotificationsTab: View {
    let pet: Pet
    @ObservedObject private var news = KikoNews.shared
    @State private var trusted = AppNotificationWatcher.trusted
    @State private var on = KikoUpdates.appAlerts
    @State private var summaries = KikoUpdates.summaries
    @State private var readAloud = KikoUpdates.readAloud
    @State private var startupBrief = KikoUpdates.startupBrief
    @State private var muted = Set(KikoUpdates.mutedApps)
    @State private var known = KikoUpdates.knownApps
    private let tick = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                HStack {
                    RowLabel(title: trusted ? "Read notifications · Allowed" : "Read notifications · Not allowed",
                             hint: trusted ? "Kiko can see banners from other apps as they arrive."
                                           : "1. Press Allow.  2. In the window that opens, switch Kiko on. That's all.")
                    Spacer()
                    if !trusted { Button("Allow") { AppNotificationWatcher.requestPermission() }.buttonStyle(.borderedProminent) }
                }
                Toggle(isOn: $on) {
                    RowLabel(title: "Tell me about other apps", hint: "She tells you each message as it arrives, and sums them up when three pile up or you're back.")
                }
                .onChange(of: on) { KikoUpdates.appAlerts = $0 }
            }
            Section("How Kiko tells you") {
                Toggle(isOn: $summaries) {
                    RowLabel(title: "Summaries", hint: "Shortens each update to one line, and sums up several at once. Uses Apple's on-device model when your Mac has it.")
                }
                .onChange(of: summaries) { KikoUpdates.summaries = $0 }
                Toggle(isOn: $readAloud) {
                    RowLabel(title: "Read aloud", hint: "Says it out loud with your Mac's voice. Off: she just squeaks.")
                }
                .onChange(of: readAloud) { KikoUpdates.readAloud = $0 }
                Toggle(isOn: $startupBrief) {
                    RowLabel(title: "Brief when you start your Mac", hint: "A hello with the weather, your next event and anything waiting. Also after waking it from a long sleep.")
                }
                .onChange(of: startupBrief) { KikoUpdates.startupBrief = $0 }
                HStack {
                    RowLabel(title: "Hear what you missed", hint: "Press \(HotKeys.recapLabel) anywhere and Kiko sums it up for you.")
                    Spacer()
                    Button("Tell me") { pet.recapNow() }
                }
            }
            Section("Which apps") {
                if known.isEmpty {
                    Text("No apps yet. An app is added here the first time it sends you a notification.")
                        .font(.caption).foregroundColor(.secondary)
                }
                ForEach(known, id: \.self) { app in
                    Toggle(app, isOn: Binding(
                        get: { !muted.contains(app) },
                        set: { v in
                            if v { muted.remove(app) } else { muted.insert(app) }
                            KikoUpdates.mutedApps = Array(muted)
                        }))
                }
                HStack {
                    RowLabel(title: "See what it looks like", hint: "Kiko walks over with a pretend message. Nothing is sent to anyone.")
                    Spacer()
                    Button("Show me") { pet.testAppUpdate() }
                }
            }
            Section("Recent") {
                let items = news.recent.filter { !$0.fromAgent }
                if items.isEmpty { Text("Nothing yet.").foregroundColor(.secondary) }
                ForEach(Array(items.prefix(8))) { NewsRow(item: $0) }
                Text("Notification text stays in memory on this Mac. Nothing is saved or sent anywhere.")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .onReceive(tick) { _ in
            trusted = AppNotificationWatcher.trusted
            known = KikoUpdates.knownApps
        }
    }
}

// MARK: Sound

private struct SoundTab: View {
    let pet: Pet
    @State private var on = KikoUpdates.sounds
    @State private var volume = KikoUpdates.volume
    @State private var voice = KikoUpdates.voice
    private let voices = KikoVoice.voices

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $on) {
                    RowLabel(title: "Sounds", hint: "Chirps, purrs, munching and the odd snore. \(HotKeys.muteLabel) anywhere to mute.")
                }
                .onChange(of: on) { KikoUpdates.sounds = $0 }
                HStack {
                    Image(systemName: "speaker.fill").foregroundColor(.secondary)
                    Slider(value: $volume, in: 0...1)
                        .onChange(of: volume) { KikoUpdates.volume = $0 }
                    Image(systemName: "speaker.wave.3.fill").foregroundColor(.secondary)
                    Text("\(Int(volume * 100))%").monospacedDigit().frame(width: 40, alignment: .trailing)
                }
                .disabled(!on)
                HStack {
                    RowLabel(title: "Play a sound", hint: SoundBoard.shared.hasSounds ? "One of her noises, at this volume." : "Her sounds aren't installed yet.")
                    Spacer()
                    Button("Play") { SoundBoard.shared.play(KikoSound.allCases.randomElement() ?? .chirp) }
                        .disabled(!on || !SoundBoard.shared.hasSounds)
                }
            }
            Section("Reading voice") {
                Picker("Voice", selection: $voice) {
                    Text("System voice").tag("")
                    ForEach(voices, id: \.identifier) { v in
                        Text(label(v)).tag(v.identifier)
                    }
                }
                .onChange(of: voice) { KikoUpdates.voice = $0 }
                HStack {
                    RowLabel(title: "Hear it", hint: "Used when Read aloud is on, and for \(HotKeys.recapLabel).")
                    Spacer()
                    Button("Hear it") { KikoVoice.shared.say("Hi! I'm Kiko. Claude just finished your notch fix.") }
                }
                Text("Apple's Premium voices sound much more natural, and they're free: System Settings → Accessibility → Spoken Content → System voice → Manage Voices.")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: .kikoSoundsChanged)) { _ in on = KikoUpdates.sounds }
    }

    private func label(_ v: AVSpeechSynthesisVoice) -> String {
        let q = v.quality == .premium ? " · Premium" : (v.quality == .enhanced ? " · Enhanced" : "")
        return "\(v.name) (\(v.language))\(q)"
    }
}
