import AppKit
import SwiftUI

/// "Kiko Home": Kiko's main window. Overview has her needs, care and games;
/// Today has everything she has done today (what used to be the "Kiko's day" card).
final class HomeWindow: NSPanel {
    static let size = NSSize(width: 580, height: 600)
    private let model: HomeModel

    init(pet: Pet, onOpenSettings: @escaping () -> Void) {
        model = HomeModel()
        super.init(
            contentRect: NSRect(origin: .zero, size: HomeWindow.size),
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

        let hostingView = NSHostingView(rootView: KikoHomeView(pet: pet, model: model, onOpenSettings: onOpenSettings))
        hostingView.sizingOptions = []
        contentView = hostingView
        contentView?.frame = NSRect(origin: .zero, size: HomeWindow.size)
        contentView?.autoresizingMask = [.width, .height]
    }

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
        .padding(.top, 30)
        .padding(.bottom, 22)
        .frame(width: HomeWindow.size.width, height: HomeWindow.size.height)
        .kikoWindowBackground()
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
            Text("Kiko Home").font(KikoTheme.title()).foregroundColor(.kikoInk)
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
                HStack(alignment: .bottom, spacing: 4) {
                    KikoSprite(name: sleeping ? "life_curl" : "wave_2", height: 104)
                    KikoSprite(name: "prop_stalk", height: 92)
                }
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
                    action("Feed bamboo", "leaf.fill", .kikoBamboo) { pet.feed(); sync() }
                    action("Give an apple", "applelogo", .kikoTerracotta) { pet.apple(); sync() }
                    action("Nap", "moon.zzz.fill", .kikoInkSoft) { pet.nap() }
                    action("Dance", "music.note", .kikoGold) { pet.dance() }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                KikoSectionTitle(text: "Play")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    game("run_2", "Laser pointer", active: laserActive) { pet.toggleLaser(); sync() }
                    game("peek_2", "Butterfly", active: butterflyActive) { pet.toggleButterfly(); sync() }
                    game("tug_1", "Tug of war", active: false) { pet.startTug() }
                    game("prop_leaves", "Catch the leaves", active: false) { pet.startLeafGame() }
                }
            }
        }
    }

    private func action(_ title: String, _ icon: String, _ tint: Color, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 15)).foregroundColor(tint)
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundColor(.kikoInk).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: KikoTheme.controlRadius + 2).fill(Color.kikoRaised))
            .overlay(RoundedRectangle(cornerRadius: KikoTheme.controlRadius + 2).stroke(Color.kikoBorder, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func game(_ sprite: String, _ title: String, active: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 10) {
                KikoSprite(name: sprite, height: 26).frame(width: 34)
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(.kikoInk).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: active ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 15))
                    .foregroundColor(active ? .kikoTerracotta : .kikoInkSoft)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: KikoTheme.controlRadius + 2)
                .fill(active ? Color.kikoTerracotta.opacity(0.12) : Color.kikoCard))
            .overlay(RoundedRectangle(cornerRadius: KikoTheme.controlRadius + 2)
                .stroke(active ? Color.kikoTerracotta : Color.kikoBorder, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: today

    private var today: some View {
        let c = stats.today
        let rows: [(String, String, String)] = [
            ("pawprint.fill", "Steps", number(c.steps)),
            ("macwindow", "Window visits", number(c.windowVisits)),
            ("arrow.up.to.line", "Bamboo climbs", number(c.climbs)),
            ("moon.zzz.fill", "Naps", number(c.naps)),
            ("fork.knife", "Snacks", number(c.snacks)),
            ("heart.fill", "Pets and strokes", number(c.pets)),
            ("gamecontroller.fill", "Games", "\(number(c.games)) · won \(number(c.gameWins))"),
            ("circle.fill", "Laser catches", number(c.laserCatches)),
            ("ladybug.fill", "Butterflies caught", number(c.butterflyCatches)),
            ("music.note", "Dances", number(c.dances)),
            ("video.fill", "Calls", number(c.meetings)),
            ("clock.fill", "Time together", duration(c.seconds))
        ]
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(Self.todayOut.string(from: Date())).font(KikoTheme.section).foregroundColor(.kikoInk)
                    Text(c.steps + c.games + c.naps + c.snacks + c.pets > 0 ? "Here's her day so far."
                                                                             : "Nothing yet today. Come and play!")
                        .font(KikoTheme.caption).foregroundColor(.kikoInkSoft)
                }
                Spacer()
                KikoSprite(name: "desk_sit", height: 46)
            }
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 10) {
                        Image(systemName: row.0).font(.system(size: 11)).foregroundColor(.kikoTerracotta).frame(width: 18)
                        Text(row.1).font(KikoTheme.body).foregroundColor(.kikoInk)
                        Spacer()
                        Text(row.2).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundColor(.kikoInk)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6.5)
                    if i < rows.count - 1 { Divider().overlay(Color.kikoBorder.opacity(0.6)).padding(.leading, 42) }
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
