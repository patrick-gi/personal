import Foundation
import Network
import Observation

/// Watches network reachability so the store can explain offline states and reconcile purchases
/// when connectivity returns. It never sends anything itself.
@MainActor
@Observable
final class ConnectivityMonitor {
    private(set) var isOnline = true
    var onReconnect: (() -> Void)?

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.hinovaiq.lovequest.connectivity")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                guard let self else { return }
                let wasOffline = !self.isOnline
                self.isOnline = online
                if online && wasOffline { self.onReconnect?() }
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}
