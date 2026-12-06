import AVFoundation
import UIKit

/// Sound effects and haptics. Sound is off by default and nothing ever autoplays:
/// effects only play in response to a tap, and only when the user turned sound on in Settings.
@MainActor
final class FeedbackManager {
    enum Effect: String, CaseIterable {
        case cardFlip = "card_flip"
        case chime = "chime"
    }

    var soundEnabled = false
    var hapticsEnabled = true
    /// Soft original ambient loop. Off by default; when on, it plays only during a game session.
    var ambientEnabled = false {
        didSet { if !ambientEnabled { stopAmbient() } }
    }
    private var ambientPlayer: AVAudioPlayer?

    private var players: [Effect: AVAudioPlayer] = [:]
    private let impact = UIImpactFeedbackGenerator(style: .soft)
    private let notification = UINotificationFeedbackGenerator()

    init() {
        // Ambient: respects the silent switch and mixes with the user's own music.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    func play(_ effect: Effect) {
        guard soundEnabled else { return }
        let player: AVAudioPlayer
        if let cached = players[effect] {
            player = cached
        } else {
            guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "wav"),
                  let created = try? AVAudioPlayer(contentsOf: url) else { return }
            created.volume = 0.5
            created.prepareToPlay()
            players[effect] = created
            player = created
        }
        player.currentTime = 0
        player.play()
    }

    func startAmbient() {
        guard ambientEnabled else { return }
        if ambientPlayer == nil {
            guard let url = Bundle.main.url(forResource: "ambient", withExtension: "wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) else { return }
            player.numberOfLoops = -1
            player.volume = 0
            player.prepareToPlay()
            ambientPlayer = player
        }
        guard let player = ambientPlayer, !player.isPlaying else { return }
        player.play()
        player.setVolume(0.25, fadeDuration: 2)
    }

    func stopAmbient() {
        guard let player = ambientPlayer, player.isPlaying else { return }
        player.setVolume(0, fadeDuration: 0.8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak player] in if player?.volume == 0 { player?.pause() } }
    }

    /// Light tick used while dragging a card past the swipe threshold.
    func selection() {
        guard hapticsEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func tap() {
        guard hapticsEnabled else { return }
        impact.impactOccurred()
    }

    func success() {
        guard hapticsEnabled else { return }
        notification.notificationOccurred(.success)
    }

    /// A card was revealed or completed.
    func cardAdvanced() {
        tap()
        play(.cardFlip)
    }

    func celebrate() {
        success()
        play(.chime)
    }
}
