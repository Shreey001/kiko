import AppKit
import SwiftUI

/// Main "Kiko Home" dashboard window accessible after onboarding or via the menu bar.
final class HomeWindow: NSPanel {
    init(pet: Pet, onOpenStats: @escaping () -> Void) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 660),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        title = "Kiko Home"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        // NOTE: .canJoinAllSpaces and .moveToActiveSpace cannot be combined
        // (AppKit throws) — canJoinAllSpaces alone is what her other panels use.
        collectionBehavior = [.canJoinAllSpaces]
        isReleasedWhenClosed = false

        let rootView = KikoHomeView(pet: pet, onOpenStats: onOpenStats)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        contentView = hostingView
        contentView?.frame = NSRect(x: 0, y: 0, width: 600, height: 660)
        contentView?.autoresizingMask = [.width, .height]
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        orderFrontRegardless()
        makeKey()
        // Pin to the intended size, centered on the mouse's screen (the
        // hosting view may have inflated the panel to fullscreen size).
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            let area = screen.visibleFrame
            var winFrame = frameRect(forContentRect: NSRect(x: 0, y: 0, width: 600, height: 660))
            winFrame.origin = NSPoint(
                x: area.midX - winFrame.width / 2,
                y: area.midY - winFrame.height / 2 + area.height * 0.03
            )
            setFrame(winFrame, display: false)
            contentView?.frame = NSRect(x: 0, y: 0, width: winFrame.width, height: winFrame.height)
        }
    }
}

// MARK: - SwiftUI Dashboard View

private struct KikoHomeView: View {
    let pet: Pet
    let onOpenStats: () -> Void

    @State private var energy: Double = 80
    @State private var joy: Double = 80
    @State private var fullness: Double = 80
    @State private var isHidden: Bool = false
    @State private var laserActive: Bool = false
    @State private var butterflyActive: Bool = false

    @State private var notchLounge: Bool
    @State private var musicDances: Bool
    @State private var windowAdventures: Bool
    @State private var callBehavior: CallBehavior

    private let timer = Timer.publish(every: 0.8, on: .main, in: .common).autoconnect()

    // Palette matching StatsWindow.swift & WelcomeWindow.swift
    private let bgPaper = Color(red: 1.0, green: 0.985, blue: 0.96)
    private let cardFill = Color(red: 0.965, green: 0.935, blue: 0.895)
    private let borderTone = Color(red: 0.90, green: 0.81, blue: 0.71)
    private let inkPrimary = Color(red: 0.28, green: 0.17, blue: 0.11)
    private let inkSecondary = Color(red: 0.50, green: 0.38, blue: 0.30)
    private let accentTerracotta = Color(red: 0.88, green: 0.37, blue: 0.18)
    private let accentBamboo = Color(red: 0.30, green: 0.62, blue: 0.34)
    private let accentGold = Color(red: 0.86, green: 0.62, blue: 0.18)

    init(pet: Pet, onOpenStats: @escaping () -> Void) {
        self.pet = pet
        self.onOpenStats = onOpenStats
        _notchLounge = State(initialValue: pet.notchLounge)
        _musicDances = State(initialValue: pet.musicDances)
        _windowAdventures = State(initialValue: pet.windowAdventures)
        _callBehavior = State(initialValue: pet.callBehavior)
    }

    var body: some View {
        VStack(spacing: 16) {
            // Top Bar Header
            HStack(spacing: 10) {
                Text("Kiko Home 🎋")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(inkPrimary)

                statusBadge

                Spacer()

                Button(action: onOpenStats) {
                    HStack(spacing: 5) {
                        Image(systemName: "chart.bar.fill")
                        Text("View Stats")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(cardFill))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(borderTone, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 26)

            // Hero Pet Card + Vitals + Care Actions
            HStack(spacing: 18) {
                HStack(alignment: .bottom, spacing: 4) {
                    HomeSpriteView(name: pet.mode == .sleep ? "life_curl" : "wave_2", height: 104)
                    HomeSpriteView(name: "prop_stalk", height: 92)
                }
                .frame(width: 150)

                VStack(alignment: .leading, spacing: 10) {
                    statBar(icon: "bolt.fill", label: "Energy", value: energy, color: accentTerracotta)
                    statBar(icon: "sparkles", label: "Joy", value: joy, color: accentGold)
                    statBar(icon: "pawprint.fill", label: "Fullness", value: fullness, color: accentBamboo)

                    HStack(spacing: 8) {
                        careButton(title: "Feed Bamboo", icon: "leaf.fill", tint: accentBamboo) {
                            pet.feed()
                            syncState()
                        }
                        careButton(title: "Give Apple", icon: "apple.logo", tint: accentTerracotta) {
                            pet.apple()
                            syncState()
                        }
                        careButton(title: "Nap", icon: "moon.zzz.fill", tint: inkSecondary) {
                            pet.nap()
                        }
                        careButton(title: "Dance", icon: "music.note", tint: inkSecondary) {
                            pet.dance()
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 14).fill(cardFill.opacity(0.65)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(borderTone, lineWidth: 1))

            // Quick Games & Toys
            VStack(alignment: .leading, spacing: 8) {
                Text("Quick Games & Toys")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(inkPrimary)

                HStack(spacing: 10) {
                    gameCard(sprite: "run_2", title: "Laser", active: laserActive) {
                        pet.toggleLaser()
                        syncState()
                    }
                    gameCard(sprite: "peek_2", title: "Butterfly", active: butterflyActive) {
                        pet.toggleButterfly()
                        syncState()
                    }
                    gameCard(sprite: "tug_1", title: "Tug", active: false) {
                        pet.startTug()
                    }
                    gameCard(sprite: "prop_leaves", title: "Leaves", active: false) {
                        pet.startLeafGame()
                    }
                }
            }

            // Settings & Behaviors
            VStack(alignment: .leading, spacing: 8) {
                Text("Settings & Behaviors")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(inkPrimary)

                VStack(spacing: 0) {
                    toggleRow(
                        title: "Notch Island in Fullscreen",
                        subtitle: "Moves Kiko to the top notch island when apps are fullscreen",
                        isOn: $notchLounge
                    ) { val in
                        pet.notchLounge = val
                        UserDefaults.standard.set(val, forKey: "kiko.notch")
                    }

                    Divider().background(borderTone)

                    toggleRow(
                        title: "Dance to Music",
                        subtitle: "Rhythmically grooves with floating notes when audio plays",
                        isOn: $musicDances
                    ) { val in
                        pet.musicDances = val
                        UserDefaults.standard.set(val, forKey: "kiko.music")
                    }

                    Divider().background(borderTone)

                    toggleRow(
                        title: "Roam on Windows",
                        subtitle: "Walks, sits, and peeks along active window edges",
                        isOn: $windowAdventures
                    ) { val in
                        pet.windowAdventures = val
                        UserDefaults.standard.set(val, forKey: "kiko.windows")
                        if !val { pet.comeHere() }
                    }

                    Divider().background(borderTone)

                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Call Mode (Mic / Camera)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(inkPrimary)
                            Text(callBehavior.hint)
                                .font(.system(size: 11))
                                .foregroundColor(inkSecondary)
                        }
                        Spacer()
                        Picker("", selection: $callBehavior) {
                            ForEach(CallBehavior.allCases, id: \.self) { b in
                                Text(b.title).tag(b)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 205)
                        .onChange(of: callBehavior) { val in
                            pet.callBehavior = val
                            UserDefaults.standard.set(val.rawValue, forKey: "kiko.calls")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(cardFill.opacity(0.55)))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderTone, lineWidth: 1))
            }

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 18)
        .frame(width: 600, height: 660)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(bgPaper)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(borderTone, lineWidth: 1)
                )
        )
        .onAppear(perform: syncState)
        .onReceive(timer) { _ in syncState() }
    }

    private func syncState() {
        let s = pet.stats
        energy = s.energy
        joy = s.joy
        fullness = max(0, min(100, 100 - s.hunger))
        isHidden = pet.isHidden
        laserActive = pet.laserRunning
        butterflyActive = pet.butterflyRunning
    }

    private var statusBadge: some View {
        Button(action: {
            isHidden ? pet.show() : pet.hide()
            syncState()
        }) {
            HStack(spacing: 5) {
                Circle()
                    .fill(isHidden ? Color.gray : accentBamboo)
                    .frame(width: 7, height: 7)
                Text(isHidden ? "Hidden (Click to Show)" : "Active on Desktop")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isHidden ? inkSecondary : accentBamboo)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill((isHidden ? Color.gray : accentBamboo).opacity(0.14)))
        }
        .buttonStyle(.plain)
    }

    private func statBar(icon: String, label: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 10.5))
                    .foregroundColor(color)
                Text("\(label): \(Int(value.rounded()))%")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(inkPrimary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(borderTone.opacity(0.45))
                    Capsule()
                        .fill(color)
                        .frame(width: geo.size.width * CGFloat(max(0, min(100, value)) / 100.0))
                }
            }
            .frame(height: 7)
        }
    }

    private func careButton(title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(tint)
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(inkPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(tint.opacity(0.55), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func gameCard(sprite: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                HomeSpriteView(name: sprite, height: 22)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: active ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(active ? accentTerracotta : inkSecondary.opacity(0.75))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10).fill(active ? accentTerracotta.opacity(0.12) : cardFill.opacity(0.65)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? accentTerracotta : borderTone, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>, onChange: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(inkPrimary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(inkSecondary)
            }
        }
        .toggleStyle(.switch)
        .tint(accentTerracotta)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .onChange(of: isOn.wrappedValue, perform: onChange)
    }
}

private struct HomeSpriteView: View {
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
