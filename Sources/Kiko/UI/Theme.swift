import AppKit
import SwiftUI

/// Kiko's look in one place: warm paper and bamboo in light mode, a cosy
/// dark bark in dark mode. Every window, card and menu reads its colours here,
/// so a change in this file changes the whole app.
enum KikoTheme {
    // MARK: colours (each one follows the Mac's light/dark setting)

    /// Window background.
    static let paper = adaptive(light: (1.000, 0.985, 0.960), dark: (0.125, 0.105, 0.090))
    /// Cards sitting on the paper.
    static let card = adaptive(light: (0.965, 0.935, 0.895), dark: (0.180, 0.150, 0.128))
    /// Small controls inside cards (buttons, chips).
    static let raised = adaptive(light: (1.000, 1.000, 1.000), dark: (0.235, 0.198, 0.170))
    /// Hairlines around cards and between rows.
    static let border = adaptive(light: (0.900, 0.810, 0.710), dark: (0.330, 0.275, 0.230))
    /// Headings and main text.
    static let ink = adaptive(light: (0.280, 0.170, 0.110), dark: (0.965, 0.920, 0.870))
    /// Supporting text.
    static let inkSoft = adaptive(light: (0.500, 0.380, 0.300), dark: (0.760, 0.680, 0.600))
    /// Kiko's fur: the main accent.
    static let terracotta = adaptive(light: (0.880, 0.370, 0.180), dark: (0.960, 0.490, 0.290))
    /// Bamboo green: food, "on", healthy.
    static let bamboo = adaptive(light: (0.300, 0.620, 0.340), dark: (0.450, 0.760, 0.470))
    /// Warm gold: joy.
    static let gold = adaptive(light: (0.860, 0.620, 0.180), dark: (0.950, 0.740, 0.330))

    // MARK: shapes and type

    static let windowRadius: CGFloat = 20
    static let cardRadius: CGFloat = 14
    static let controlRadius: CGFloat = 9
    /// Height of the title bar band in Home and Welcome (a unified toolbar).
    static let titlebarHeight: CGFloat = 52

    static func title(_ size: CGFloat = 20) -> Font { .system(size: size, weight: .bold, design: .rounded) }
    static let section = Font.system(size: 13, weight: .semibold)
    static let body = Font.system(size: 12.5, weight: .medium)
    static let caption = Font.system(size: 11)

    // MARK: helpers

    private static func adaptive(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        }
    }
}

extension Color {
    static let kikoPaper = Color(nsColor: KikoTheme.paper)
    static let kikoCard = Color(nsColor: KikoTheme.card)
    static let kikoRaised = Color(nsColor: KikoTheme.raised)
    static let kikoBorder = Color(nsColor: KikoTheme.border)
    static let kikoInk = Color(nsColor: KikoTheme.ink)
    static let kikoInkSoft = Color(nsColor: KikoTheme.inkSoft)
    static let kikoTerracotta = Color(nsColor: KikoTheme.terracotta)
    static let kikoBamboo = Color(nsColor: KikoTheme.bamboo)
    static let kikoGold = Color(nsColor: KikoTheme.gold)
}

// MARK: shared building blocks

extension View {
    /// A soft card: filled, hairline border, rounded.
    func kikoCard(radius: CGFloat = KikoTheme.cardRadius, padding: CGFloat = 14) -> some View {
        self.padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.kikoCard))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.kikoBorder, lineWidth: 1))
    }

    /// The paper background of a whole Kiko window.
    func kikoWindowBackground() -> some View {
        background(
            RoundedRectangle(cornerRadius: KikoTheme.windowRadius, style: .continuous)
                .fill(Color.kikoPaper)
                .overlay(RoundedRectangle(cornerRadius: KikoTheme.windowRadius, style: .continuous)
                    .stroke(Color.kikoBorder, lineWidth: 1))
        )
    }
}

/// A small section heading in cards and windows.
struct KikoSectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(KikoTheme.section).foregroundColor(.kikoInk)
    }
}

/// One of Kiko's sprites at its true proportions.
struct KikoSprite: View {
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

/// A labelled progress bar for Kiko's needs (energy, joy, fullness).
struct KikoMeter: View {
    let icon: String
    let label: String
    let value: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5)).foregroundColor(color)
                Text(label).font(.system(size: 12, weight: .semibold)).foregroundColor(.kikoInk)
                Spacer()
                Text("\(Int(value.rounded()))%")
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .foregroundColor(.kikoInkSoft)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.kikoBorder.opacity(0.55))
                    Capsule().fill(color)
                        .frame(width: geo.size.width * CGFloat(max(0, min(100, value)) / 100))
                }
            }
            .frame(height: 6)
        }
    }
}

/// A painted picture from Sprites/Art (an icon, a Kiko scene, a game card, bamboo),
/// with a plain SF Symbol as a stand-in if the picture is missing.
struct KikoArt: View {
    let name: String
    var size: CGFloat = 20
    var fallback: String = "leaf.fill"

    var body: some View {
        if let img = Sprites.picture(name) {
            Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            Image(systemName: fallback).font(.system(size: size * 0.7)).foregroundColor(.kikoTerracotta)
                .frame(width: size, height: size)
        }
    }
}

extension KikoTheme {
    /// A painted icon sized for menus (18 pt), falling back to an SF Symbol.
    static func menuIcon(_ art: String, fallback: String) -> NSImage? {
        if let src = Sprites.picture("icon_" + art) {
            let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { r in
                src.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
                return true
            }
            return img
        }
        return NSImage(systemSymbolName: fallback, accessibilityDescription: nil)
    }
}

/// A bamboo decoration from Sprites/Art, stretched to a width at its own proportions. Draws nothing if missing.
struct KikoDecor: View {
    let name: String
    let width: CGFloat

    var body: some View {
        if let img = Sprites.picture(name) {
            Image(nsImage: img).resizable().interpolation(.high)
                .frame(width: width, height: width * img.size.height / max(1, img.size.width))
        }
    }
}

extension NSWindow {
    /// How Kiko's own windows (Home, Settings, Welcome) behave: they stay put when you
    /// click another app, follow you to every desktop, and also show over full-screen apps.
    func kikoWindowBehaviour() {
        hidesOnDeactivate = false          // NSPanel hides on deactivate by default; Kiko is never "active" for long
        level = .floating
        // Note: .canJoinAllSpaces must not be combined with .moveToActiveSpace (AppKit throws).
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
    }

    /// The same title bar as Settings for Kiko's own painted windows (Home, Welcome):
    /// a taller band with the window buttons centred in it and the window's name beside
    /// them, while the paper background still runs underneath. SwiftUI content should
    /// ignore the safe area and start `KikoTheme.titlebarHeight` from the top.
    func kikoTitlebar() {
        titleVisibility = .visible
        titlebarAppearsTransparent = true
        let bar = NSToolbar(identifier: "kiko.titlebar")
        bar.allowsUserCustomization = false
        toolbar = bar
        toolbarStyle = .unified
        titlebarSeparatorStyle = .none
    }
}

