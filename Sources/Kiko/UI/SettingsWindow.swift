import AppKit
import SwiftUI

/// Kiko's Settings (⌘,): a standard Mac settings window with four tabs.
/// Everything that used to live in the long Settings submenu is here.
/// Which Settings tab is showing, so other parts of Kiko can open a specific one.
final class SettingsModel: ObservableObject {
    @Published var tab: SettingsTab = .general
}

final class SettingsWindow: NSWindow {
    private let model = SettingsModel()

    init(pet: Pet, onShowWelcome: @escaping () -> Void) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 540, height: 500),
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
    case general = "General", behaviour = "Behaviour", movement = "Movement", notch = "Notch", effects = "Effects", alerts = "Agent alerts"

    var art: String {
        switch self {
        case .general: return "icon_settings"
        case .behaviour: return "icon_steps"
        case .movement: return "icon_comehere"
        case .notch: return "icon_dance"
        case .effects: return "icon_effects"
        case .alerts: return "icon_alerts"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .behaviour: return "pawprint"
        case .movement: return "figure.walk"
        case .notch: return "capsule.fill"
        case .effects: return "sparkles"
        case .alerts: return "bell.badge"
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
                case .alerts: AlertsTab(pet: pet)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 540, height: 500)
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
    @State private var typing = KikoPrefs.typingReactions
    @State private var typingReady = false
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
            Section("Typing") {
                Toggle(isOn: $typing) {
                    RowLabel(title: "Type along with you",
                             hint: "She types on her little laptop while you type. Only counts key presses, never what you type.")
                }
                .onChange(of: typing) { on in
                    KikoPrefs.typingReactions = on
                    pet.syncTypingMonitor()
                    typingReady = pet.typingReady
                }
                if typing && !typingReady {
                    HStack {
                        RowLabel(title: "Needs Input Monitoring",
                                 hint: "Turn Kiko on in System Settings → Privacy & Security → Input Monitoring.")
                        Spacer()
                        Button("Open Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
            }
            Section("Music") {
                Toggle(isOn: $music) {
                    RowLabel(title: "Dance when music plays", hint: "Grooves along with little floating notes.")
                }
                .onChange(of: music) { KikoPrefs.setMusic(pet, $0) }
            }
        }
        .formStyle(.grouped)
        .onAppear { typingReady = pet.typingReady }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in typingReady = pet.typingReady }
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

private struct AlertsTab: View {
    let pet: Pet
    @State private var copied = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Kiko tells you when Claude Code, Codex or a terminal job finishes, or needs you.")
                    Text("Tools drop a note into ~/.kiko/inbox and Kiko shows it in the notch.")
                        .font(.caption).foregroundColor(.secondary)
                }
                .padding(.vertical, 2)
            }
            Section("Set up") {
                HStack {
                    RowLabel(title: "Claude Code hooks", hint: "Paste them into ~/.claude/settings.json.")
                    Spacer()
                    Button(copied ? "Copied" : "Copy hooks") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(AgentInbox.claudeHooks, forType: .string)
                        copied = true
                    }
                }
                HStack {
                    RowLabel(title: "Inbox folder", hint: "Where alerts arrive.")
                    Spacer()
                    Button("Open folder") { NSWorkspace.shared.open(AgentInbox.folder) }
                }
            }
            Section {
                HStack {
                    RowLabel(title: "Try it", hint: "Kiko shows a pretend alert.")
                    Spacer()
                    Button("Send a test alert") { pet.alert(kind: "done", message: "this is a test alert 🎋") }
                }
            }
        }
        .formStyle(.grouped)
    }
}
