import AppKit
import SwiftUI

/// Kiko's Settings (⌘,): a standard Mac settings window with four tabs.
/// Everything that used to live in the long Settings submenu is here.
final class SettingsWindow: NSWindow {
    init(pet: Pet, onShowWelcome: @escaping () -> Void) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 430),
                   styleMask: [.titled, .closable, .miniaturizable],
                   backing: .buffered, defer: false)
        title = "Kiko Settings"
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces]
        let host = NSHostingView(rootView: KikoSettingsView(pet: pet, onShowWelcome: onShowWelcome))
        host.sizingOptions = []
        contentView = host
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        if !isVisible { center() }
        makeKeyAndOrderFront(nil)
    }
}

private struct KikoSettingsView: View {
    let pet: Pet
    let onShowWelcome: () -> Void

    var body: some View {
        TabView {
            GeneralTab(pet: pet, onShowWelcome: onShowWelcome)
                .tabItem { Label("General", systemImage: "gearshape") }
            BehaviourTab(pet: pet)
                .tabItem { Label("Behaviour", systemImage: "pawprint") }
            EffectsTab(pet: pet)
                .tabItem { Label("Effects", systemImage: "sparkles") }
            AlertsTab(pet: pet)
                .tabItem { Label("Agent alerts", systemImage: "bell.badge") }
        }
        .padding(.top, 8)
        .frame(width: 520, height: 430)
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
    @State private var windows: Bool
    @State private var music: Bool
    @State private var notch: Bool
    @State private var calls: CallBehavior

    init(pet: Pet) {
        self.pet = pet
        _wander = State(initialValue: pet.wander)
        _windows = State(initialValue: pet.windowAdventures)
        _music = State(initialValue: pet.musicDances)
        _notch = State(initialValue: pet.notchLounge)
        _calls = State(initialValue: pet.callBehavior)
    }

    var body: some View {
        Form {
            Section("Getting around") {
                Toggle(isOn: $wander) {
                    RowLabel(title: "Wander on her own", hint: "Walks, explores and naps around your screen.")
                }
                .onChange(of: wander) { KikoPrefs.setWander(pet, $0) }
                Toggle(isOn: $windows) {
                    RowLabel(title: "Climb on my windows", hint: "Sits, peeks and hangs from window edges.")
                }
                .onChange(of: windows) { KikoPrefs.setWindows(pet, $0) }
                Toggle(isOn: $notch) {
                    RowLabel(title: "Wait in the notch in full screen",
                             hint: "A tiny Kiko waits in a black island at the top and shows alerts there.")
                }
                .onChange(of: notch) { KikoPrefs.setNotch(pet, $0) }
            }
            Section("Music and calls") {
                Toggle(isOn: $music) {
                    RowLabel(title: "Dance when music plays", hint: "Grooves along with little floating notes.")
                }
                .onChange(of: music) { KikoPrefs.setMusic(pet, $0) }
                Picker(selection: $calls) {
                    ForEach(CallBehavior.allCases, id: \.self) { b in
                        Text(b.title.replacingOccurrences(of: " 🤫", with: "")).tag(b)
                    }
                } label: {
                    RowLabel(title: "During calls", hint: calls.hint)
                }
                .onChange(of: calls) { KikoPrefs.setCalls(pet, $0) }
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
