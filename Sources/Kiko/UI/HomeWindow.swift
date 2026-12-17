import AppKit
import SwiftUI

/// "Kiko Home": Kiko's main window. Overview has her needs, care and games;
/// Today has everything she has done today (what used to be the "Kiko's day" card).
final class HomeWindow: NSPanel {
    static let size = NSSize(width: 580, height: 664)
    private let model: HomeModel

    init(pet: Pet, onOpenSettings: @escaping () -> Void) {
        model = HomeModel()
        super.init(
            contentRect: NSRect(origin: .zero, size: HomeWindow.size),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        title = "Kiko Home"
        kikoTitlebar()
        isMovableByWindowBackground = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        kikoWindowBehaviour()

        let hostingView = NSHostingView(rootView: KikoHomeView(pet: pet, model: model, onOpenSettings: onOpenSettings))
        hostingView.sizingOptions = []
        contentView = hostingView
        contentView?.frame = NSRect(origin: .zero, size: HomeWindow.size)
        contentView?.autoresizingMask = [.width, .height]
    }

    /// Esc closes the window, like ⌘W and the close button.
    override func cancelOperation(_ sender: Any?) { performClose(nil) }

    func present(tab: HomeTab = .overview) {
        model.tab = tab
        NSApp.activate(ignoringOtherApps: true)
        orderFrontRegardless()
        makeKey()
        // Pin to the intended size, centred on the mouse's screen (the
        // hosting view may have inflated the panel to full-screen size).
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            let area = screen.visibleFrame
            var winFrame = frameRect(forContentRect: NSRect(origin: .zero, size: HomeWindow.size))
            winFrame.origin = NSPoint(
                x: area.midX - winFrame.width / 2,
                y: area.midY - winFrame.height / 2 + area.height * 0.03
            )
            setFrame(winFrame, display: false)
            contentView?.frame = NSRect(x: 0, y: 0, width: winFrame.width, height: winFrame.height)
        }
    }
}

enum HomeTab: String, CaseIterable {
    case overview = "Overview"
    case today = "Today"
}

/// Lets the menu open Home straight onto a tab.
final class HomeModel: ObservableObject {
    @Published var tab: HomeTab = .overview
}

// MARK: - The view

private struct KikoHomeView: View {
    @ObservedObject private var presence = KikoPresence.shared
    let pet: Pet
    @ObservedObject var model: HomeModel
    let onOpenSettings: () -> Void

    @State private var stats = Stats()
    @State private var isHidden = false
    @State private var laserActive = false
    @State private var butterflyActive = false
    @State private var sleeping = false

    private let timer = Timer.publish(every: 0.8, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            Picker("", selection: $model.tab) {
                ForEach(HomeTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)

            switch model.tab {
            case .overview: overview
            case .today: today
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 26)
        .padding(.top, KikoTheme.titlebarHeight + 4)
        .padding(.bottom, 22)
        .frame(width: HomeWindow.size.width, height: HomeWindow.size.height)
        .kikoWindowBackground()
        .ignoresSafeArea()
        .tint(.kikoTerracotta)
        .onAppear(perform: sync)
        .onReceive(timer) { _ in sync() }
    }

    private func sync() {
        if model.tab == .today { pet.refreshStatsDay() }
        stats = pet.stats
        isHidden = pet.isHidden
        laserActive = pet.laserRunning
        butterflyActive = pet.butterflyRunning
        sleeping = pet.mode == .sleep || pet.mode == .branch
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 10) {
            statusBadge
            Spacer()
            Button(action: onOpenSettings) {
                Label("Settings", systemImage: "gearshape")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.kikoInk)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: KikoTheme.controlRadius).fill(Color.kikoCard))
                    .overlay(RoundedRectangle(cornerRadius: KikoTheme.controlRadius).stroke(Color.kikoBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var statusBadge: some View {
        Button(action: {
            isHidden ? pet.show() : pet.hide()
            sync()
        }) {
            HStack(spacing: 5) {
                Circle().fill(isHidden ? Color.kikoInkSoft : Color.kikoBamboo).frame(width: 7, height: 7)
                Text(isHidden ? "Hidden · show" : "On your desktop")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isHidden ? .kikoInkSoft : .kikoBamboo)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill((isHidden ? Color.kikoInkSoft : Color.kikoBamboo).opacity(0.14)))
        }
        .buttonStyle(.plain)
        .help(isHidden ? "Bring Kiko back" : "Hide Kiko")
    }

    // MARK: overview

    private var overview: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 20) {
                // While Kiko is out of her picture (her first hello), only her bamboo spot shows.
                // A placeholder for an animated Kiko later.
                ZStack {
                    if presence.outOfHome {
                        KikoArt(name: "scene_bamboo", size: 136, fallback: "leaf.fill").transition(.opacity)
                    } else {
                        KikoArt(name: sleeping ? "scene_sleep" : "scene_sit", size: 136, fallback: "pawprint.fill").transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.45), value: presence.outOfHome)
                .background(GeometryReader { g in
                    // Where the picture sits in the window, so Kiko can step out of exactly that spot.
                    Color.clear
                        .onAppear { presence.pictureFrame = g.frame(in: .global) }
                        .onChange(of: g.frame(in: .global)) { presence.pictureFrame = $0 }
                })
                .frame(width: 150)

                VStack(alignment: .leading, spacing: 11) {
                    KikoMeter(icon: "bolt.fill", label: "Energy", value: stats.energy, color: .kikoTerracotta)
                    KikoMeter(icon: "sparkles", label: "Joy", value: stats.joy, color: .kikoGold)
                    KikoMeter(icon: "leaf.fill", label: "Full", value: max(0, min(100, 100 - stats.hunger)), color: .kikoBamboo)
                }
            }
            .kikoCard(padding: 16)

            VStack(alignment: .leading, spacing: 8) {
                KikoSectionTitle(text: "Look after her")
                HStack(spacing: 8) {
                    action("Feed bamboo", "feed", "leaf.fill") { pet.feed(); sync() }
                    action("Give an apple", "apple", "applelogo") { pet.apple(); sync() }
                    action("Nap", "nap", "moon.zzz.fill") { pet.nap() }
                    action("Dance", "dance", "music.note") { pet.dance() }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                KikoSectionTitle(text: "Play")
                HStack(spacing: 10) {
                    game("card_laser", "Laser", active: laserActive) { pet.toggleLaser(); sync() }
                    game("card_butterfly", "Butterfly", active: butterflyActive) { pet.toggleButterfly(); sync() }
                    game("card_tug", "Tug of war", active: false) { pet.startTug() }
                    game("card_leaves", "Leaves", active: false) { pet.startLeafGame() }
                }
            }
        }
    }

    private func action(_ title: String, _ art: String, _ fallback: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 6) {
                KikoArt(name: "icon_" + art, size: 30, fallback: fallback)
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundColor(.kikoInk).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: KikoTheme.controlRadius + 2).fill(Color.kikoRaised))
            .overlay(RoundedRectangle(cornerRadius: KikoTheme.controlRadius + 2).stroke(Color.kikoBorder, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// A painted game card; a running toy gets a terracotta ring and a stop badge.
    private func game(_ card: String, _ title: String, active: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    KikoArt(name: card, size: 112, fallback: "gamecontroller.fill")
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(active ? Color.kikoTerracotta : Color.kikoBorder, lineWidth: active ? 2.5 : 1))
                    if active {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .padding(6)
                            .background(Circle().fill(Color.kikoTerracotta))
                            .padding(6)
                    }
                }
                Text(active ? "\(title) · on" : title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(active ? .kikoTerracotta : .kikoInk)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(active ? "Stop" : "Play")
    }

    // MARK: today

    private var today: some View {
        let c = stats.today
        let rows: [(String, String, String)] = [
            ("steps", "Steps", number(c.steps)),
            ("window", "Window visits", number(c.windowVisits)),
            ("climb", "Bamboo climbs", number(c.climbs)),
            ("nap", "Naps", number(c.naps)),
            ("snacks", "Snacks", number(c.snacks)),
            ("pets", "Pets and strokes", number(c.pets)),
            ("play", "Games", "\(number(c.games)) · won \(number(c.gameWins))"),
            ("laser", "Laser catches", number(c.laserCatches)),
            ("butterfly", "Butterflies caught", number(c.butterflyCatches)),
            ("dance", "Dances", number(c.dances)),
            ("time", "Time together", duration(c.seconds))
        ]
        let hasToday = c.steps + c.games + c.naps + c.snacks + c.pets > 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(Self.todayOut.string(from: Date())).font(KikoTheme.section).foregroundColor(.kikoInk)
                    Text(hasToday ? "Here's her day so far."
                                                                             : "Nothing yet today. Come and play!")
                        .font(KikoTheme.caption).foregroundColor(.kikoInkSoft)
                }
                Spacer()
                KikoArt(name: hasToday ? "scene_apple" : "scene_sleep", size: 54, fallback: "pawprint.fill")
            }
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 10) {
                        KikoArt(name: "icon_" + row.0, size: 20, fallback: "circle.fill")
                        Text(row.1).font(KikoTheme.body).foregroundColor(.kikoInk)
                        Spacer()
                        Text(row.2).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundColor(.kikoInk)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4.5)
                    if i < rows.count - 1 { Divider().overlay(Color.kikoBorder.opacity(0.6)).padding(.leading, 44) }
                }
            }
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: KikoTheme.cardRadius, style: .continuous).fill(Color.kikoCard))
            .overlay(RoundedRectangle(cornerRadius: KikoTheme.cardRadius, style: .continuous).stroke(Color.kikoBorder, lineWidth: 1))

            let all = stats.lifetime
            Text("All time: \(count(all.steps, "step")) · \(count(all.games, "game")) · \(count(all.climbs, "climb")) · since \(dayLabel(stats.firstDay))")
                .font(KikoTheme.caption).foregroundColor(.kikoInkSoft)
        }
    }

    // MARK: formatting

    private static let decimals: NumberFormatter = { let f = NumberFormatter(); f.numberStyle = .decimal; return f }()
    private static let dayIn: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f }()
    private static let dayOut: DateFormatter = { let f = DateFormatter(); f.dateFormat = "d MMM yyyy"; return f }()
    private static let todayOut: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEEE, d MMMM"; return f }()

    private func number(_ n: Int) -> String { Self.decimals.string(from: NSNumber(value: n)) ?? "\(n)" }
    private func count(_ n: Int, _ word: String) -> String { "\(number(n)) \(word)\(n == 1 ? "" : "s")" }

    private func duration(_ seconds: Double) -> String {
        let secs = Int(seconds)
        if secs <= 0 { return "–" }
        if secs < 60 { return "\(secs)s" }
        let mins = secs / 60
        if mins < 60 { return "\(mins)m" }
        return "\(mins / 60)h \(mins % 60)m"
    }

    private func dayLabel(_ key: String) -> String {
        guard let d = Self.dayIn.date(from: key) else { return key.isEmpty ? "today" : key }
        return Self.dayOut.string(from: d)
    }
}

/// Whether Kiko has stepped out of her Home picture (during her first hello).
final class KikoPresence: ObservableObject {
    static let shared = KikoPresence()
    @Published var outOfHome = false
    /// The Home picture's frame in the window's content (top-left origin), from SwiftUI.
    var pictureFrame: CGRect = .zero

    /// The picture's frame on screen, for the window it's in.
    func pictureOnScreen(in window: NSWindow) -> CGRect? {
        guard pictureFrame.width > 0, let content = window.contentView else { return nil }
        let f = pictureFrame, h = content.bounds.height, w = window.frame
        return CGRect(x: w.minX + f.minX, y: w.minY + (h - f.maxY), width: f.width, height: f.height)
    }
}
