import Foundation
import GameKit
import Observation
import UIKit
import LoveQuestCore

/// Real-time play with a partner on another device, over an Apple Game Center match.
///
/// Fully separate from offline play: nothing here runs until someone taps "Play from different places"
/// or accepts an invite, so the app works the same without internet or a Game Center account.
/// Game Center carries messages between the two devices; LoveQuest runs no server and stores nothing.
@MainActor
@Observable
final class RemotePlayController: NSObject {
    enum Stage: Equatable {
        case idle
        case signingIn
        case inviting
        case connecting
        case waitingForStart
        case playing
        case ended(String)
    }

    private(set) var stage: Stage = .idle
    private(set) var remote: RemoteSession?
    private(set) var partnerName = "Your partner"
    /// Drives the full-screen remote play screen.
    var isPresented = false

    @ObservationIgnored private let library: ContentLibrary
    @ObservationIgnored private var match: GKMatch?
    @ObservationIgnored private var role: RemoteRole?
    @ObservationIgnored private var hostChoice: (config: SessionConfig, products: Set<StoreProduct>)?
    @ObservationIgnored private var localName = ""
    @ObservationIgnored private var helloSent = false
    @ObservationIgnored private var partnerVerified = false
    @ObservationIgnored private var listenerRegistered = false
    @ObservationIgnored private var recorded = false

    /// Remembered so invites still arrive after a relaunch. Holds a flag only, no personal data.
    private static let usedKey = "remotePlayUsed"

    init(library: ContentLibrary) {
        self.library = library
    }

    /// Called at launch. Signs in to Game Center quietly only if remote play was used before,
    /// so a first, offline launch never shows a Game Center prompt.
    func restoreIfPreviouslyUsed() {
        guard UserDefaults.standard.bool(forKey: Self.usedKey) else { return }
        authenticate(presentingUI: false) { _ in }
    }

    // MARK: Hosting

    /// Host: choose the game here, then pick a friend in Apple's invite screen.
    func startHosting(config: SessionConfig, products: Set<StoreProduct>, localName: String) {
        reset()
        role = .host
        hostChoice = (config, products)
        self.localName = localName
        isPresented = true
        stage = .signingIn
        authenticate(presentingUI: true) { [weak self] ok in
            guard let self, self.stage == .signingIn else { return }
            ok ? self.presentInviteScreen() : self.end("Sign in to Game Center in the Settings app to play from different places.")
        }
    }

    private func presentInviteScreen() {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.inviteMessage = "Want to play LoveQuest together?"
        guard let vc = GKMatchmakerViewController(matchRequest: request) else {
            end("Couldn't open the invite screen. Please try again.")
            return
        }
        vc.matchmakingMode = .inviteOnly
        vc.matchmakerDelegate = self
        stage = .inviting
        present(vc)
    }

    // MARK: Joining

    private func accept(_ invite: GKInvite) {
        reset()
        role = .guest
        localName = GKLocalPlayer.local.displayName
        isPresented = true
        guard let vc = GKMatchmakerViewController(invite: invite) else {
            end("This invite is no longer available.")
            return
        }
        vc.matchmakerDelegate = self
        stage = .connecting
        present(vc)
    }

    // MARK: Playing

    /// A tap on this device. `text` is a typed answer or guess (sent only after both confirm the reveal).
    func tap(_ action: RemoteAction, text: String? = nil) {
        guard var r = remote else { return }
        let out = r.local(action, text: text)
        remote = r
        send(out)
        recordIfFinished()
    }

    func canTap(_ action: RemoteAction) -> Bool { remote?.canAct(action) ?? false }

    /// Leave from this device: tell the partner, disconnect, close the screen.
    func leave() {
        if var r = remote {
            send(r.leave())
            remote = r
            recordIfFinished()
        }
        match?.disconnect()
        match = nil
        isPresented = false
        reset()
    }

    /// Set by the app so finished remote sessions count toward Journey like local ones.
    @ObservationIgnored var onFinished: ((GameSession) -> Void)?

    // MARK: Private

    private func handle(_ message: RemoteMessage) {
        if case .hello = message {
            switch RemoteSession.checkHello(message, library: library) {
            case .success(let name)?:
                partnerVerified = true
                if !name.isEmpty { partnerName = name }
                if role == .host, let choice = hostChoice, remote == nil {
                    var config = choice.config
                    config.nicknames = [localName, partnerName]
                    let (session, start) = RemoteSession.host(config: config, hostProducts: choice.products, library: library)
                    remote = session
                    send([start])
                    stage = .playing
                } else if role == .guest {
                    stage = .waitingForStart
                }
            case .failure(let error)?:
                end(error.description)
            case nil:
                break
            }
            return
        }
        if case .start = message, role == .guest, partnerVerified, remote == nil {
            remote = RemoteSession.guest(start: message, library: library)
            stage = remote == nil ? .ended("Couldn't start the session.") : .playing
            return
        }
        guard var r = remote else { return }
        let out = r.receive(message)
        remote = r
        send(out)
        if r.partnerLeft { stage = .ended("\(partnerName) left the session.") }
        recordIfFinished()
    }

    private func recordIfFinished() {
        guard !recorded, let r = remote, r.session.phase == .finished else { return }
        recorded = true
        onFinished?(r.session)
    }

    private func sendHelloIfReady() {
        guard let match, match.expectedPlayerCount == 0, !helloSent else { return }
        helloSent = true
        if localName.isEmpty { localName = GKLocalPlayer.local.displayName }
        UserDefaults.standard.set(true, forKey: Self.usedKey)
        if role == .host, stage != .playing { stage = .connecting }
        send([.hello(protocolVersion: remoteProtocolVersion, contentFingerprint: library.fingerprint, nickname: localName)])
    }

    private func send(_ messages: [RemoteMessage]) {
        guard let match else { return }
        for message in messages {
            // Reliable, in-order delivery to the one other player. Never logged.
            guard let data = try? message.encoded() else { continue }
            try? match.sendData(toAllPlayers: data, with: .reliable)
        }
    }

    private func end(_ reason: String) {
        stage = .ended(reason)
        match?.disconnect()
        match = nil
    }

    private func reset() {
        match?.delegate = nil
        match = nil
        remote = nil
        role = nil
        hostChoice = nil
        helloSent = false
        partnerVerified = false
        recorded = false
        partnerName = "Your partner"
        stage = .idle
    }

    private func authenticate(presentingUI: Bool, completion: @escaping (Bool) -> Void) {
        let player = GKLocalPlayer.local
        if player.isAuthenticated {
            registerListener()
            completion(true)
            return
        }
        player.authenticateHandler = { [weak self] viewController, _ in
            Task { @MainActor in
                guard let self else { return }
                if let viewController {
                    if presentingUI { self.present(viewController) } else { completion(false) }
                    return
                }
                let ok = GKLocalPlayer.local.isAuthenticated
                if ok { self.registerListener() }
                completion(ok)
            }
        }
    }

    private func registerListener() {
        guard !listenerRegistered else { return }
        listenerRegistered = true
        GKLocalPlayer.local.register(self)
    }

    private func present(_ viewController: UIViewController) {
        guard let root = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return }
        var top = root
        while let next = top.presentedViewController { top = next }
        top.present(viewController, animated: true)
    }
}

// MARK: - Game Center callbacks

extension RemotePlayController: GKMatchmakerViewControllerDelegate {
    nonisolated func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        Task { @MainActor in
            viewController.dismiss(animated: true)
            self.isPresented = false
            self.reset()
        }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        Task { @MainActor in
            viewController.dismiss(animated: true)
            self.end("Couldn't connect. Check that you're both online, then try again.")
        }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        Task { @MainActor in
            viewController.dismiss(animated: true)
            self.match = match
            match.delegate = self
            if self.stage != .playing { self.stage = .connecting }
            self.sendHelloIfReady()
        }
    }
}

extension RemotePlayController: GKMatchDelegate {
    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        guard let message = try? RemoteMessage.decode(data) else { return }
        Task { @MainActor in self.handle(message) }
    }

    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        Task { @MainActor in
            switch state {
            case .connected:
                self.sendHelloIfReady()
            case .disconnected:
                self.handle(.leave)
                if self.remote == nil { self.end("\(self.partnerName) disconnected.") }
            default:
                break
            }
        }
    }
}

extension RemotePlayController: GKLocalPlayerListener {
    nonisolated func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        Task { @MainActor in self.accept(invite) }
    }
}
