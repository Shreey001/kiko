import AppKit
import AVFoundation

/// Kiko's little noises. Files live in Sprites/Sounds (chirp, alert, purr, munch, snore, yawn, startled);
/// any that are missing simply stay quiet.
enum KikoSound: String, CaseIterable {
    case chirp, alert, purr, munch, snore, yawn, startled
}

final class SoundBoard {
    static let shared = SoundBoard()
    private var players: [KikoSound: AVAudioPlayer] = [:]
    private var lastPlayed: [KikoSound: Date] = [:]

    func play(_ s: KikoSound, volume scale: Float = 1) {
        guard KikoUpdates.sounds, KikoUpdates.volume > 0 else { return }
        if let t = lastPlayed[s], Date().timeIntervalSince(t) < 1.2 { return }     // no machine-gun repeats
        guard let p = player(s) else { return }
        lastPlayed[s] = Date()
        p.volume = Float(KikoUpdates.volume) * scale
        p.currentTime = 0
        p.play()
    }

    func stopAll() { players.values.forEach { $0.stop() } }

    var hasSounds: Bool { KikoSound.allCases.contains { Sprites.soundURL($0.rawValue) != nil } }

    private func player(_ s: KikoSound) -> AVAudioPlayer? {
        if let p = players[s] { return p }
        guard let url = Sprites.soundURL(s.rawValue), let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.prepareToPlay()
        players[s] = p
        return p
    }
}
