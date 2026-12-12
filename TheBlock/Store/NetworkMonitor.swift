import Network
import Observation

/// What the store needs to know about the connection. The real one wraps `NWPathMonitor`;
/// tests use a fake that flips on command.
@MainActor
protocol NetworkStatus: AnyObject {
    var isOnline: Bool { get }
    /// Called on the main actor each time the connection goes up or down.
    var onChange: (@MainActor (Bool) -> Void)? { get set }
    func start()
    func stop()
}

@MainActor @Observable
final class NetworkMonitor: NetworkStatus {
    /// Online until the first path update says otherwise.
    private(set) var isOnline = true

    @ObservationIgnored var onChange: (@MainActor (Bool) -> Void)?
    // Only touched on the main actor and in deinit, when nothing else can reach this object.
    @ObservationIgnored nonisolated(unsafe) private var monitor: NWPathMonitor?

    /// Starts watching. Updates arrive on the main queue, one after another, in order.
    func start() {
        guard monitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            MainActor.assumeIsolated { self?.update(online) }
        }
        monitor.start(queue: .main)
        self.monitor = monitor
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
    }

    deinit {
        monitor?.cancel()
    }

    private func update(_ online: Bool) {
        guard online != isOnline else { return }
        isOnline = online
        onChange?(online)
    }
}
