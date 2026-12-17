import AppKit
import ServiceManagement
import SwiftUI

/// 6-step first-launch guide: meet Kiko, her life, the notch, keeping you posted (set up right here), how she tells you, ready.
final class WelcomeWindow: NSPanel {
    /// Versioned: when the guide is redesigned, everyone sees the new one once.
    static let completedKey = "kiko.onboardingCompleted.v2"

    static var shouldShowOnLaunch: Bool {
        !UserDefaults.standard.bool(forKey: completedKey)
    }

    init(pet: Pet, onFinish: (() -> Void)? = nil) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 540),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        title = "Welcome to Kiko"
        kikoTitlebar()
        isMovableByWindowBackground = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        kikoWindowBehaviour()

        let rootView = WelcomeOnboardingView(pet: pet) { [weak self] in
            UserDefaults.standard.set(true, forKey: Self.completedKey)
            self?.close()
            onFinish?()
        }
        let hostingView = NSHostingView(rootView: rootView)
        // Stop the hosting view from resizing the panel to its fitting
        // size (which made it a narrow 246pt-wide strip); we pin the
        // window frame ourselves in present().
        hostingView.sizingOptions = []
        contentView = hostingView
        // Pin the hosting view to the intended content size so SwiftUI's
        // flexible content can't inflate the panel to fullscreen size.
        contentView?.frame = NSRect(x: 0, y: 0, width: 600, height: 540)
        contentView?.autoresizingMask = [.width, .height]
    }

    override func close() {
        // Closing via the red button counts as skipping the tour.
        UserDefaults.standard.set(true, forKey: Self.completedKey)
        super.close()
    }

    /// Esc closes the window, like ⌘W and the close button.
    override func cancelOperation(_ sender: Any?) { performClose(nil) }

    func present() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let screen = screen {
            let area = screen.visibleFrame
            setFrameOrigin(NSPoint(
                x: area.midX - frame.width / 2,
                y: area.midY - frame.height / 2 + area.height * 0.04
            ))
        }
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
    }
}

// MARK: - SwiftUI Onboarding Flow

private struct WelcomeOnboardingView: View {
    let pet: Pet
    let onComplete: () -> Void

    @State private var step = 0
    @State private var launchAtLogin: Bool
    @State private var refresh = 0
    @State private var trusted = AppNotificationWatcher.trusted
    @State private var summaries = KikoUpdates.summaries
    @State private var readAloud = KikoUpdates.readAloud
    @State private var startupBrief = KikoUpdates.startupBrief
    @State private var sounds = KikoUpdates.sounds
    private let tick = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    private let totalSteps = 6

    // Colours come from KikoTheme so this guide matches every other window, in light and dark.
    private let bgPaper = Color.kikoPaper
    private let cardFill = Color.kikoCard
    private let borderTone = Color.kikoBorder
    private let inkPrimary = Color.kikoInk
    private let inkSecondary = Color.kikoInkSoft
    private let accentTerracotta = Color.kikoTerracotta

    init(pet: Pet, onComplete: @escaping () -> Void) {
        self.pet = pet
        self.onComplete = onComplete
        if #available(macOS 13.0, *) {
            _launchAtLogin = State(initialValue: SMAppService.mainApp.status == .enabled)
        } else {
            _launchAtLogin = State(initialValue: false)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)

            Group {
                switch step {
                case 0: stepWelcome
                case 1: stepHerLife
                case 2: stepNotch
                case 3: stepKeepsPosted
                case 4: stepHowSheTells
                default: stepReady
                }
            }
            .padding(.horizontal, 32)
            .transition(.opacity.combined(with: .scale(scale: 0.98)))
            .animation(.easeInOut(duration: 0.2), value: step)

            Spacer(minLength: 16)

            // Navigation Bar
            HStack(spacing: 12) {
                if step > 0 {
                    Button(action: { step -= 1 }) {
                        Text("Back")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(inkPrimary)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 9)
                            .background(Capsule().stroke(borderTone, lineWidth: 1.2))
                    }
                    .buttonStyle(.plain)
                }

                Button(action: advance) {
                    HStack(spacing: 6) {
                        Text(primaryButtonTitle)
                        Image(systemName: step == totalSteps - 1 ? "pawprint.fill" : "arrow.right")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(accentTerracotta))
                }
                .buttonStyle(.plain)
            }

            // Progress Dots
            HStack(spacing: 7) {
                ForEach(0..<totalSteps, id: \.self) { idx in
                    Circle()
                        .fill(idx == step ? accentTerracotta : borderTone.opacity(0.65))
                        .frame(width: idx == step ? 8 : 6, height: idx == step ? 8 : 6)
                        .onTapGesture { step = idx }
                }
            }
            .padding(.top, 14)
            .padding(.bottom, 22)
        }
        .padding(.top, KikoTheme.titlebarHeight)
        .onReceive(tick) { _ in trusted = AppNotificationWatcher.trusted; refresh += 1 }
        .frame(width: 600, height: 540)
        .kikoWindowBackground()
        .ignoresSafeArea()
    }

    private var primaryButtonTitle: String {
        switch step {
        case 0: return "Get Started"
        case totalSteps - 1: return "Meet Kiko"
        default: return "Next"
        }
    }

    private func advance() {
        if step < totalSteps - 1 {
            step += 1
        } else {
            applyLaunchAtLogin(launchAtLogin)
            pet.wave()
            onComplete()
        }
    }

    // MARK: - Step 1: Welcome

    private var stepWelcome: some View {
        VStack(spacing: 14) {
            KikoArt(name: "scene_wave", size: 160, fallback: "pawprint.fill")

            Text("Hi, I'm Kiko 🎋")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(inkPrimary)

            Text("A little red panda who lives on your Mac. I wander, nap, dance to your songs,\nand come running when something needs you.")
                .font(.system(size: 13.5))
                .foregroundColor(inkSecondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                featurePill(icon: "pawprint.fill", text: "Lives on your desktop")
                featurePill(icon: "capsule.fill", text: "Moves into the notch")
                featurePill(icon: "bell.badge.fill", text: "Keeps you posted")
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Step 2: Her life

    private var stepHerLife: some View {
        VStack(spacing: 14) {
            header(
                title: "Her little life",
                subtitle: "Click to pet her, drag to carry her, and find everything else under her face in the menu bar."
            )

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                miniFeatureTile(sprite: "trot_1", title: "Wanders & trots")
                miniFeatureTile(sprite: "swing_2", title: "Sits on windows")
                miniFeatureTile(sprite: "dm_shuffle_1", title: "Dances to songs")
                miniFeatureTile(sprite: "life_eat", title: "Bamboo snacks")
                miniFeatureTile(sprite: "run8_3", title: "Games & chases")
                miniFeatureTile(sprite: "sw_3", title: "Naps when you're away")
            }
        }
    }

    // MARK: - Step 3: The notch

    private var stepNotch: some View {
        VStack(spacing: 14) {
            header(
                title: "She moves into your notch",
                subtitle: "In full-screen apps she tucks herself into the notch, or stays there always if you like."
            )

            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(red: 0.14, green: 0.14, blue: 0.16))
                    .frame(height: 96)
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 4).fill(accentTerracotta.opacity(0.8)).frame(width: 22, height: 22)
                    Text("2:14").font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundColor(.white.opacity(0.85))
                        .padding(.leading, 5)
                    Spacer(minLength: 0)
                    KikoSprite(name: "dm_headphones_2", height: 26)
                }
                .padding(.horizontal, 12)
                .frame(width: 250, height: 34)
                .background(Capsule().fill(Color.black))
                .padding(.top, 10)
            }

            card {
                noteRow("music.note", "Now Playing: the song's poster and time, with Kiko dancing beside the notch.")
                noteRow("timer", "Focus timers and reminders, plus your next calendar event.")
                noteRow("airpodspro", "Little heads-ups: AirPods connected, charging, low battery.")
            }
        }
    }

    // MARK: - Step 4: Keeps you posted

    private var stepKeepsPosted: some View {
        VStack(spacing: 12) {
            header(
                title: "She keeps you posted",
                subtitle: "Kiko runs over with news, so you can look away while things finish."
            )

            card {
                cardTitle("sparkles", "Coding agents",
                          "When Claude Code, Gemini or Codex finishes or needs your OK, she tells you what it did. Sessions you start after connecting report to her.")
                VStack(spacing: 7) {
                    ForEach(AgentKind.allCases) { agentRow($0) }
                }
                .padding(.leading, 32)
            }

            card {
                HStack(alignment: .top) {
                    cardTitle("bell.badge", "Other apps",
                              "WhatsApp, Mail, Slack, anything that shows a banner. The text stays on your Mac.")
                    Spacer(minLength: 8)
                    if trusted {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11.5, weight: .semibold)).foregroundColor(.green)
                    } else {
                        smallButton("Allow", filled: true) { AppNotificationWatcher.requestPermission() }
                    }
                }
                if !trusted {
                    Text("Press Allow, then switch Kiko on in the list that opens. You can do this later in Settings.")
                        .font(.system(size: 10.5)).foregroundColor(inkSecondary).padding(.leading, 32)
                }
            }
        }
    }

    // MARK: - Step 5: How she tells you

    private var stepHowSheTells: some View {
        VStack(spacing: 12) {
            header(
                title: "How she tells you",
                subtitle: "Pick what suits you. Everything here is in Settings too."
            )

            card {
                toggleRow("Summaries", "One short line per update, and a sum-up when several pile up.", $summaries)
                    .onChange(of: summaries) { KikoUpdates.summaries = $0 }
                Divider()
                toggleRow("Read aloud", "Says it out loud with your Mac's voice. Off: she just squeaks.", $readAloud)
                    .onChange(of: readAloud) { KikoUpdates.readAloud = $0 }
                Divider()
                toggleRow("Morning brief", "When you start your Mac: weather, your next event and anything waiting.", $startupBrief)
                    .onChange(of: startupBrief) { KikoUpdates.startupBrief = $0 }
                Divider()
                toggleRow("Her sounds", "Chirps, purrs, munching and the odd snore.", $sounds)
                    .onChange(of: sounds) {
                        KikoUpdates.sounds = $0
                        if $0 { SoundBoard.shared.play(.chirp) }
                        NotificationCenter.default.post(name: .kikoSoundsChanged, object: nil)
                    }
            }

            HStack(spacing: 22) {
                keycap(HotKeys.recapLabel, "what did I miss?")
                keycap(HotKeys.muteLabel, "sounds on / off")
            }
            .padding(.top, 2)
        }
    }

    // MARK: - Step 6: Ready

    private var stepReady: some View {
        VStack(spacing: 14) {
            header(
                title: "Kiko is ready!",
                subtitle: "Look for her face in your menu bar. Everything lives there."
            )

            HStack(spacing: 18) {
                KikoArt(name: "scene_apple", size: 120, fallback: "pawprint.fill")
                if let face = Sprites.menuBarIcon("kiko") {
                    VStack(spacing: 6) {
                        HStack(spacing: 10) {
                            Image(systemName: "wifi").foregroundColor(inkSecondary)
                            Image(nsImage: face).renderingMode(.template).foregroundColor(inkPrimary)
                            Image(systemName: "battery.75percent").foregroundColor(inkSecondary)
                        }
                        .font(.system(size: 13))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.kikoRaised))
                        .overlay(Capsule().stroke(borderTone, lineWidth: 1))
                        Text("her menu").font(.system(size: 10.5)).foregroundColor(inkSecondary)
                    }
                }
            }

            VStack(spacing: 0) {
                Toggle(isOn: $launchAtLogin) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open Kiko at login")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(inkPrimary)
                        Text("She's there when you start your Mac, with your morning brief.")
                            .font(.system(size: 11))
                            .foregroundColor(inkSecondary)
                    }
                }
                .toggleStyle(.switch)
                .tint(accentTerracotta)
                .padding(12)

                Divider().background(borderTone)

                HStack(spacing: 10) {
                    Image(systemName: "heart.fill")
                        .foregroundColor(accentTerracotta)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Made in Nepal, for the red pandas of Nepal")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(inkPrimary)
                        Text("Fewer than 10,000 remain in the wild. Support Red Panda Network from her menu.")
                            .font(.system(size: 11))
                            .foregroundColor(inkSecondary)
                    }
                    Spacer()
                }
                .padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(cardFill.opacity(0.65)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderTone, lineWidth: 1))
        }
    }

    // MARK: - Helpers

    private func header(title: String, subtitle: String) -> some View {
        VStack(spacing: 5) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(inkPrimary)
            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundColor(inkSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private func featurePill(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundColor(accentTerracotta)
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(inkPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(cardFill))
        .overlay(Capsule().stroke(borderTone, lineWidth: 0.8))
    }

    private func previewCard<Content: View>(caption: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 8) {
            content()
            Text(caption)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(inkPrimary)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(cardFill.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderTone, lineWidth: 1))
    }

    private func miniFeatureTile(sprite: String, title: String) -> some View {
        VStack(spacing: 6) {
            KikoSprite(name: sprite, height: 54)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(inkPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(cardFill.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderTone, lineWidth: 1))
    }

    private func agentRow(_ a: AgentKind) -> some View {
        let installed = AgentConnect.isInstalled(a)
        let connected = AgentConnect.isConnected(a)
        return HStack(spacing: 8) {
            Circle().fill(connected ? Color.green : (installed ? accentTerracotta.opacity(0.5) : borderTone))
                .frame(width: 7, height: 7)
            Text(a.rawValue).font(.system(size: 12.5, weight: .semibold)).foregroundColor(installed ? inkPrimary : inkSecondary)
            Text(connected ? "Connected" : (installed ? "Not connected" : "Not on this Mac"))
                .font(.system(size: 11)).foregroundColor(inkSecondary)
            Spacer()
            if installed {
                smallButton(connected ? "Disconnect" : "Connect", filled: !connected) {
                    if connected { try? AgentConnect.disconnect(a) } else { try? AgentConnect.connect(a) }
                    refresh += 1
                }
            }
        }
        .id("\(a.rawValue)-\(refresh)")
    }

    private func smallButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(filled ? .white : inkPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(filled ? accentTerracotta : Color.kikoRaised))
                .overlay(Capsule().stroke(filled ? Color.clear : borderTone, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(cardFill.opacity(0.65)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderTone, lineWidth: 1))
    }

    private func cardTitle(_ icon: String, _ title: String, _ hint: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundColor(accentTerracotta).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(inkPrimary)
                Text(hint).font(.system(size: 11)).foregroundColor(inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func toggleRow(_ title: String, _ hint: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundColor(inkPrimary)
                Text(hint).font(.system(size: 10.5)).foregroundColor(inkSecondary)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(accentTerracotta)
    }

    private func keycap(_ keys: String, _ label: String) -> some View {
        HStack(spacing: 8) {
            Text(keys)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.kikoRaised))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(borderTone, lineWidth: 1))
                .shadow(color: .black.opacity(0.08), radius: 0, y: 1.5)
            Text(label).font(.system(size: 11.5)).foregroundColor(inkSecondary)
        }
    }

    private func noteRow(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).font(.system(size: 11)).foregroundColor(accentTerracotta).frame(width: 16)
            Text(text).font(.system(size: 11.5)).foregroundColor(inkPrimary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                // Fails gracefully when run unbundled via `swift run`
            }
        }
    }
}
