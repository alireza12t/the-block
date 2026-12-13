import AuctionKit
import Network
import Observation
import Synchronization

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

/// The network settings the service reads on every call. Its own small object, so the service can
/// be built before the store finishes initializing.
final class NetworkConditions: Sendable {
    #if DEBUG
    private let state: Mutex<(profile: NetworkProfile, isOnline: Bool, failNext: Bool)>

    init(profile: NetworkProfile, isOnline: Bool) {
        state = Mutex((profile, isOnline, false))
    }

    /// When set, the next bid or Buy now fails as if the network dropped. A Debug-only test hook.
    var failsNextRequest: Bool {
        get { state.withLock { $0.failNext } }
        set { state.withLock { $0.failNext = newValue } }
    }

    /// True once, if a failure was asked for, and clears it.
    func takeForcedFailure() -> Bool {
        state.withLock { state in
            defer { state.failNext = false }
            return state.failNext
        }
    }
    #else
    private let state: Mutex<(profile: NetworkProfile, isOnline: Bool)>

    init(profile: NetworkProfile, isOnline: Bool) {
        state = Mutex((profile, isOnline))
    }
    #endif

    var profile: NetworkProfile {
        get { state.withLock { $0.profile } }
        set { state.withLock { $0.profile = newValue } }
    }

    var isOnline: Bool {
        get { state.withLock { $0.isOnline } }
        set { state.withLock { $0.isOnline = newValue } }
    }
}
