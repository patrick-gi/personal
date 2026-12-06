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
