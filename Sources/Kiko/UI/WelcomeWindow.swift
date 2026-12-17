import AppKit
import ServiceManagement
import SwiftUI

/// 5-step first-launch onboarding window for Kiko.
final class WelcomeWindow: NSPanel {
    static let completedKey = "kiko.onboardingCompleted"

    static var shouldShowOnLaunch: Bool {
        !UserDefaults.standard.bool(forKey: completedKey)
    }

    init(pet: Pet, onFinish: (() -> Void)? = nil) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 450),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        title = "Welcome to Kiko"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces]
        isReleasedWhenClosed = false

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
        contentView?.frame = NSRect(x: 0, y: 0, width: 560, height: 450)
        contentView?.autoresizingMask = [.width, .height]
    }

    override func close() {
        // Closing via the red button counts as skipping the tour.
        UserDefaults.standard.set(true, forKey: Self.completedKey)
        super.close()
    }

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
    @State private var callBehavior: CallBehavior
    @State private var launchAtLogin: Bool
    @State private var copiedHooks = false

    private let totalSteps = 5

    // Palette matching StatsWindow.swift
    private let bgPaper = Color(red: 1.0, green: 0.985, blue: 0.96)
    private let cardFill = Color(red: 0.965, green: 0.935, blue: 0.895)
    private let borderTone = Color(red: 0.90, green: 0.81, blue: 0.71)
    private let inkPrimary = Color(red: 0.28, green: 0.17, blue: 0.11)
    private let inkSecondary = Color(red: 0.50, green: 0.38, blue: 0.30)
    private let accentTerracotta = Color(red: 0.88, green: 0.37, blue: 0.18)

    init(pet: Pet, onComplete: @escaping () -> Void) {
        self.pet = pet
        self.onComplete = onComplete
        _callBehavior = State(initialValue: pet.callBehavior)
        if #available(macOS 13.0, *) {
            _launchAtLogin = State(initialValue: SMAppService.mainApp.status == .enabled)
        } else {
            _launchAtLogin = State(initialValue: false)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            Group {
                switch step {
                case 0: stepWelcome
                case 1: stepDesktopAndNotch
                case 2: stepPlayFeedGroove
                case 3: stepEtiquetteAndAgents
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
        .frame(width: 560, height: 450)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(bgPaper)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(borderTone, lineWidth: 1)
                )
        )
    }

    private var primaryButtonTitle: String {
        switch step {
        case 0: return "Get Started"
        case totalSteps - 1: return "Meet Kiko"
        default: return "Next"
        }
    }

    private func advance() {
        // Persist the call-behavior pick as the user moves through the tour.
        pet.callBehavior = callBehavior
        UserDefaults.standard.set(callBehavior.rawValue, forKey: "kiko.calls")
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
            HStack(alignment: .bottom, spacing: 6) {
                SpriteView(name: "wave_2", height: 112)
                SpriteView(name: "prop_stalk", height: 96)
                SpriteView(name: "prop_apple", height: 32)
            }

            Text("Welcome to Kiko 🎋")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(inkPrimary)

            Text("Your cozy desktop red panda companion from the Himalayas.")
                .font(.system(size: 13.5))
                .foregroundColor(inkSecondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                featurePill(icon: "pawprint.fill", text: "Roams & Climbs")
                featurePill(icon: "menubar.rectangle", text: "Lives in Your Notch")
                featurePill(icon: "lock.shield.fill", text: "Zero Permissions")
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Step 2: Desktop & Notch Life

    private var stepDesktopAndNotch: some View {
        VStack(spacing: 14) {
            header(
                title: "Desktop & Notch Life 🎋",
                subtitle: "Kiko roams your screen edges, climbs her bamboo stalk, and tucks into the notch in fullscreen."
            )

            HStack(spacing: 14) {
                previewCard(caption: "Desktop & Window edges") {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.white.opacity(0.85))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(borderTone, lineWidth: 1))
                            .frame(height: 68)
                        HStack(alignment: .bottom, spacing: 8) {
                            SpriteView(name: "walk_2", height: 64)
                            SpriteView(name: "prop_stalk", height: 74)
                        }
                        .offset(y: -36)
                    }
                    .frame(height: 115, alignment: .bottom)
                }

                previewCard(caption: "Notch Island") {
                    ZStack(alignment: .top) {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(red: 0.14, green: 0.14, blue: 0.16))
                            .frame(height: 92)
                        Capsule()
                            .fill(Color.black)
                            .frame(width: 110, height: 32)
                            .overlay(SpriteView(name: "desk_peek", height: 26))
                            .padding(.top, 8)
                    }
                    .frame(height: 115, alignment: .center)
                }
            }
        }
    }

    // MARK: - Step 3: Play, Feed & Groove

    private var stepPlayFeedGroove: some View {
        VStack(spacing: 14) {
            header(
                title: "Play, Feed & Groove 🎋",
                subtitle: "Click to pet, double-click to hop, or open the menu bar leaf for mini-games and snacks."
            )

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                miniFeatureTile(sprite: "run_2", title: "Laser Chase")
                miniFeatureTile(sprite: "peek_2", title: "Stalk Butterfly")
                miniFeatureTile(sprite: "apple_1", title: "Feed Apple & Bamboo")
                miniFeatureTile(sprite: "dance_1", title: "Dance to Music")
            }
        }
    }

    // MARK: - Step 4: Smart Etiquette & Agent Alerts

    private var stepEtiquetteAndAgents: some View {
        VStack(spacing: 12) {
            header(
                title: "Smart Etiquette & Agent Alerts 🎋",
                subtitle: "No camera or mic permissions needed—ever."
            )

            // Call Behavior Card
            HStack(spacing: 14) {
                SpriteView(name: "desk_sit", height: 58)
                VStack(alignment: .leading, spacing: 6) {
                    Text("When in calls / meetings:")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(inkPrimary)

                    Picker("", selection: $callBehavior) {
                        ForEach(CallBehavior.allCases, id: \.self) { behavior in
                            Text(behavior.title).tag(behavior)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    Text(callBehavior.hint)
                        .font(.system(size: 11))
                        .foregroundColor(inkSecondary)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(cardFill.opacity(0.65)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderTone, lineWidth: 1))

            // Agent Inbox Card
            HStack(spacing: 14) {
                SpriteView(name: "desk_wave", height: 58)
                VStack(alignment: .leading, spacing: 5) {
                    Text("AI Agent Notifications")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(inkPrimary)
                    Text("Notify when Claude Code, Codex, or terminal jobs finish (~/.kiko/inbox).")
                        .font(.system(size: 11))
                        .foregroundColor(inkSecondary)
                    Button(action: copyClaudeHooks) {
                        HStack(spacing: 5) {
                            Image(systemName: copiedHooks ? "checkmark" : "doc.on.clipboard")
                            Text(copiedHooks ? "Copied to Clipboard!" : "Copy Claude Hook")
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(borderTone, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(cardFill.opacity(0.65)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderTone, lineWidth: 1))
        }
    }

    // MARK: - Step 5: Ready

    private var stepReady: some View {
        VStack(spacing: 14) {
            header(
                title: "Kiko is Ready! 🎋",
                subtitle: "Look for the 🍃 leaf in your top menu bar anytime."
            )

            HStack(alignment: .bottom, spacing: 6) {
                SpriteView(name: "mood_charged", height: 96)
                SpriteView(name: "prop_stalk", height: 86)
            }

            VStack(spacing: 0) {
                Toggle(isOn: $launchAtLogin) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Launch Kiko at Login")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(inkPrimary)
                        Text("Starts automatically when you turn on your Mac")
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
                        Text("Made in Nepal — For the red pandas of Nepal")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(inkPrimary)
                        Text("Fewer than 10,000 remain in the wild. Support Red Panda Network in the menu.")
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
            SpriteView(name: sprite, height: 54)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(inkPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(cardFill.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderTone, lineWidth: 1))
    }

    private func copyClaudeHooks() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(AgentInbox.claudeHooks, forType: .string)
        copiedHooks = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copiedHooks = false }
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

/// Renders one of Kiko's PNG sprites at a crisp aspect ratio.
private struct SpriteView: View {
    let name: String
    let height: CGFloat

    var body: some View {
        let sprite = Sprites.get(name)
        let width = height * sprite.units.width / max(0.1, sprite.units.height)
        Image(nsImage: sprite.image)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: width, height: height)
    }
}
