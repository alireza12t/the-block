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
}

@MainActor @Observable
final class NetworkMonitor: NetworkStatus {
    /// Online until the first path update says otherwise.
    private(set) var isOnline = true

    @ObservationIgnored var onChange: (@MainActor (Bool) -> Void)?
    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private var started = false

    func start() {
        guard !started else { return }
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.update(online) }
        }
        monitor.start(queue: DispatchQueue(label: "TheBlock.NetworkMonitor", qos: .utility))
    }

    private func update(_ online: Bool) {
        guard online != isOnline else { return }
        isOnline = online
        onChange?(online)
    }
}
