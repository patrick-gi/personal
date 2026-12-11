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
        /// The guest is typing the code their partner sees.
        case enteringCode
        /// Both phones are asking Game Center for the other phone using the same code.
        case matchingCode(String)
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
    /// The last game this device tried to host, kept so "Try again" can restart it after a failure.
    @ObservationIgnored private var lastHosting: (config: SessionConfig, products: Set<StoreProduct>, localName: String)?
    @ObservationIgnored private var pendingAuth: (presentingUI: Bool, completion: (Bool, Error?) -> Void)?
    /// A Game Center sign-in screen GameKit offered while we weren't ready to show it (for example at launch).
    @ObservationIgnored private var pendingSignInScreen: UIViewController?
    @ObservationIgnored private var signInTimeout: Task<Void, Never>?

    /// How long to wait for Game Center before telling the person what to do, instead of spinning forever.
    static let signInTimeoutSeconds: Double = 20

    /// True when the last attempt to host failed before a partner joined, so "Try again" makes sense.
    private(set) var canRetry = false

    /// True on the phone that chose the game (and made the code, when playing with a code).
    var isHost: Bool { role == .host }

    /// Whether the last hosting attempt used a code instead of a Game Center invite.
    @ObservationIgnored private var hostingWithCode = false
    @ObservationIgnored private var codeSearch: Task<Void, Never>?
    /// This phone is joining a partner by typing their code (so "Try again" goes back to the code).
    @ObservationIgnored private var joiningWithCode = false

    init(library: ContentLibrary) {
        self.library = library
    }

    /// Called at every launch so Game Center invites can reach this device.
    ///
    /// GameKit only hands an accepted invite to the app (`player(_:didAccept:)`) once the local player
    /// is authenticated and a listener is registered. This used to run only on devices that had already
    /// finished a remote game, so a partner's first invite opened the app and then went nowhere, leaving
    /// the inviter stuck on "Invited". The sign-in here is quiet: if the person isn't signed in to
    /// Game Center, the sign-in screen is held back until they start remote play themselves, and when
    /// offline it simply fails. Nothing is sent to anyone until a session is started or accepted.
    func listenForInvites() {
        authenticate(presentingUI: false) { _, _ in }
    }

    // MARK: Hosting

    /// Host: choose the game here, then pick a friend in Apple's invite screen.
    /// With `withCode`, no invite is sent: this phone shows a code and the partner types it on theirs.
    func startHosting(config: SessionConfig, products: Set<StoreProduct>, localName: String, withCode: Bool = false) {
        reset()
        role = .host
        hostingWithCode = withCode
        hostChoice = (config, products)
        lastHosting = (config, products, localName)
        self.localName = localName
        isPresented = true
        stage = .signingIn
        startSignInTimeout()
        authenticate(presentingUI: true) { [weak self] ok, error in
            guard let self, self.stage == .signingIn else { return }
            self.cancelSignInTimeout()
            if ok {
                if withCode {
                    self.findMatch(code: RemoteRoomCode.make())
                } else {
                    self.presentInviteScreen()
                }
            } else {
                self.fail(Self.signInMessage(for: error))
            }
        }
    }

    /// Starts the last hosting attempt again, after a sign-in or connection failure.
    func retry() {
        if role == .guest, joiningWithCode {
            canRetry = false
            stage = .enteringCode
            return
        }
        guard let last = lastHosting else { return }
        startHosting(config: last.config, products: last.products, localName: last.localName, withCode: hostingWithCode)
    }

    // MARK: Playing with a code

    /// Partner's side: opens the screen where they type the code shown on the other phone.
    func beginJoinWithCode() {
        reset()
        role = .guest
        joiningWithCode = true
        isPresented = true
        stage = .enteringCode
    }

    /// Partner's side: signs in to Game Center, then looks for the phone showing this code.
    func join(code typed: String) {
        guard let code = RemoteRoomCode.normalize(typed) else { return }
        role = .guest
        localName = ""
        stage = .signingIn
        startSignInTimeout()
        authenticate(presentingUI: true) { [weak self] ok, error in
            guard let self, self.stage == .signingIn else { return }
            self.cancelSignInTimeout()
            if ok {
                self.localName = GKLocalPlayer.local.displayName
                self.findMatch(code: code)
            } else {
                self.fail(Self.signInMessage(for: error))
            }
        }
    }

    /// Asks Game Center for one other player in this code's group. Only phones using the same code
    /// (and a compatible app version) are matched, so no invite or Game Center friendship is needed.
    private func findMatch(code: String) {
        guard let group = RemoteRoomCode.playerGroup(for: code) else {
            fail("That code didn't work. Tap Try again.")
            return
        }
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.playerGroup = group
        stage = .matchingCode(code)
        codeSearch?.cancel()
        codeSearch = Task { [weak self] in
            do {
                let match = try await GKMatchmaker.shared().findMatch(for: request)
                guard let self, !Task.isCancelled, self.stage == .matchingCode(code) else {
                    match.disconnect()
                    return
                }
                self.match = match
                match.delegate = self
                self.stage = .connecting
                self.sendHelloIfReady()
            } catch {
                guard let self, !Task.isCancelled, self.stage == .matchingCode(code) else { return }
                if (error as NSError).domain == GKErrorDomain, (error as NSError).code == GKError.Code.cancelled.rawValue { return }
                self.fail("Couldn't find your partner with code \(code). Check you're both online and typed the same code, then tap Try again.")
            }
        }
    }

    private func stopCodeSearch() {
        guard codeSearch != nil else { return }
        codeSearch?.cancel()
        codeSearch = nil
        GKMatchmaker.shared().cancel()
    }

    private func presentInviteScreen() {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.inviteMessage = "Want to play LoveQuest together?"
        guard let vc = GKMatchmakerViewController(matchRequest: request) else {
            fail("Couldn't open the invite screen. Tap Try again.")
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

    /// Sends a typed answer to the open card. It shows on both phones until the next card.
    func reply(_ text: String) {
        guard var r = remote else { return }
        let out = r.reply(text)
        remote = r
        send(out)
    }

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

    /// Ends before a session started, offering "Try again".
    private func fail(_ reason: String) {
        cancelSignInTimeout()
        end(reason)
        canRetry = (role == .host && lastHosting != nil) || (role == .guest && joiningWithCode)
    }

    private func end(_ reason: String) {
        cancelSignInTimeout()
        stopCodeSearch()
        stage = .ended(reason)
        match?.disconnect()
        match = nil
    }

    private func reset() {
        stopCodeSearch()
        joiningWithCode = false
        match?.delegate = nil
        match = nil
        remote = nil
        role = nil
        hostChoice = nil
        helloSent = false
        partnerVerified = false
        recorded = false
        partnerName = "Your partner"
        canRetry = false
        cancelSignInTimeout()
        pendingAuth = nil
        stage = .idle
    }

    private func startSignInTimeout() {
        cancelSignInTimeout()
        signInTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.signInTimeoutSeconds))
            guard !Task.isCancelled, let self, self.stage == .signingIn else { return }
            self.pendingAuth = nil
            self.fail("Game Center didn't answer. Check that you're online and signed in to Game Center in the Settings app, then tap Try again.")
        }
    }

    private func cancelSignInTimeout() {
        signInTimeout?.cancel()
        signInTimeout = nil
    }

    /// Plain-language help for each way Game Center sign-in can fail.
    static func signInMessage(for error: Error?) -> String {
        let signIn = "Open the Settings app, tap Game Center, sign in with your Apple Account, then come back and tap Try again."
        guard let error else { return "You're not signed in to Game Center. " + signIn }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            return "Couldn't reach Game Center. Check your internet connection, then tap Try again."
        }
        guard ns.domain == GKErrorDomain, let code = GKError.Code(rawValue: ns.code) else {
            return "Couldn't sign in to Game Center (\(ns.domain) \(ns.code)). " + signIn
        }
        switch code {
        case .gameUnrecognized:
            return "Game Center isn't switched on for LoveQuest yet, so remote play can't start. This is fixed on Apple's side, not on your phone. (Game Center error 15)"
        case .notSupported:
            return "Game Center isn't available on this device."
        case .communicationsFailure, .connectionTimeout:
            return "Couldn't reach Game Center. Check your internet connection, then tap Try again."
        case .cancelled, .notAuthenticated, .userDenied, .authenticationInProgress:
            return "Game Center sign-in didn't finish. " + signIn
        case .parentalControlsBlocked, .restrictedToAutomatch:
            return "Game Center is limited on this device (Screen Time or parental controls), so remote play can't start."
        default:
            return "Couldn't sign in to Game Center (error \(ns.code)). " + signIn
        }
    }

    private func authenticate(presentingUI: Bool, completion: @escaping (Bool, Error?) -> Void) {
        let player = GKLocalPlayer.local
        if player.isAuthenticated {
            registerListener()
            completion(true, nil)
            return
        }
        pendingAuth = (presentingUI, completion)
        // GameKit offered a sign-in screen earlier (at launch) that we held back: show it now.
        if presentingUI, let screen = pendingSignInScreen {
            pendingSignInScreen = nil
            present(screen, isSignIn: true)
            return
        }
        // Setting the handler (again) asks GameKit to sign in; it answers once per change.
        player.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor in self?.authenticationChanged(viewController, error) }
        }
    }

    private func authenticationChanged(_ viewController: UIViewController?, _ error: Error?) {
        let pending = pendingAuth
        if let viewController {
            if let pending, pending.presentingUI {
                present(viewController, isSignIn: true)
            } else {
                pendingSignInScreen = viewController
                pendingAuth = nil
                pending?.completion(false, nil)
            }
            return
        }
        pendingSignInScreen = nil
        let ok = GKLocalPlayer.local.isAuthenticated
        if ok { registerListener() }
        pendingAuth = nil
        pending?.completion(ok, ok ? nil : error)
    }

    private func registerListener() {
        guard !listenerRegistered else { return }
        listenerRegistered = true
        GKLocalPlayer.local.register(self)
    }

    /// Shows a Game Center screen above everything. Waits while another screen is still sliding in
    /// (the remote play screen itself opens a moment earlier), because UIKit silently ignores a
    /// presentation started mid-animation, which used to leave "Signing in…" spinning forever.
    private func present(_ viewController: UIViewController, isSignIn: Bool = false, attempt: Int = 0) {
        guard isPresented, viewController.presentingViewController == nil else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.compactMap(\.keyWindow).first ?? scenes.flatMap(\.windows).first { $0.isKeyWindow }
        var top = window?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        guard let top, !top.isBeingPresented, !top.isBeingDismissed, top.transitionCoordinator == nil else {
            guard attempt < 40 else {
                fail("Couldn't open the Game Center screen. Tap Try again.")
                return
            }
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                self?.present(viewController, isSignIn: isSignIn, attempt: attempt + 1)
            }
            return
        }
        top.present(viewController, animated: true)
        // The person is now looking at Apple's sign-in screen; give them all the time they need.
        if isSignIn { cancelSignInTimeout() }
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
            self.fail("Couldn't connect. Check that you're both online, then tap Try again.")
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
