import AuctionKit
import Foundation
import Observation

/// What happened to a bid or Buy now, for the sheet that sent it.
enum BidOutcome: Sendable, Equatable {
    /// Accepted and saved. The receipt has the lot as it is right after.
    case placed(BidReceipt)
    /// Nothing was placed. `error.isNetworkFailure` means the request never got an answer (offer
    /// Try again); otherwise the rules said no, and `error.message(for:)` says why in plain words.
    case failed(AuctionServiceError)
}

/// The one source of truth for the screens. The buyer's ledger lives in `AuctionBackend` (the
/// pretend server); the store mirrors the snapshots it hands back and derives each lot from them.
///
/// Reading: `vehicles`, `state(for:)` (changes only when a lot really changes, so it doesn't redraw
/// every second), `now` (changes every second: only countdown labels should read it), `loadState`,
/// `isOnline`, `inFlight`, `notice`.
///
/// Acting: `placeBid`, `buyNow`, `resetDemo`, `refresh`, `retry`.
///
/// Events: each time a lot changes in a way worth telling the buyer about, an `AuctionEvent` is
/// added to `events`. The UI reacts to `events` changing, handles what `drainEvents()` returns, and
/// ignores an empty result. Events are never raised for the first look at the lots (launch, reset).
@MainActor @Observable
final class AuctionStore {
    enum LoadState: Equatable {
        case loading
        case loaded
        case failed(AuctionServiceError)
    }

    /// Everything a service needs: the backend to hand arrived requests to, the clock, and the
    /// current network settings. Tests can build their own service from it.
    struct ServiceDependencies: Sendable {
        let ledger: any LedgerAccess
        let clock: any AuctionClock
        let profile: @Sendable () async -> NetworkProfile
        let isOnline: @Sendable () async -> Bool
        #if DEBUG
        /// True once after `failsNextRequest` was set: that bid or Buy now should fail.
        let takeForcedFailure: @Sendable () async -> Bool
        #endif
    }

    // MARK: State the screens read

    /// Vehicles with a readable start time, in file order. Empty until the first load finishes.
    private(set) var vehicles: [Vehicle] = []
    private(set) var loadState: LoadState = .loading
    /// Failed first loads in a row. Back to 0 once a load works.
    private(set) var failedLoads = 0
    /// Seconds until the next automatic try after a failed first load, as scheduled, or nil when
    /// none is coming (it gave up, it is off, or nothing failed). The screen counts it down.
    private(set) var autoRetryDelay: Int?
    /// Automatic tries used since the last load that worked (see `RetryBackoff`). A tap on Retry now
    /// doesn't use one up: it takes the place of the try it cancelled, which never ran.
    private(set) var automaticTriesUsed = 0
    /// True when the automatic tries are used up and the store waits for the buyer.
    var stoppedRetryingByItself: Bool {
        retriesFailedLoads && autoRetryDelay == nil && automaticTriesUsed >= RetryBackoff.automaticTries
    }
    /// When the first load landed, in real time. Rows that appear within a moment of it fade in.
    private(set) var firstLoadedAt: Date?
    private(set) var isRefreshing = false
    /// Why the last refresh failed, or nil. The list on screen stays as it was.
    private(set) var refreshError: AuctionServiceError?
    private(set) var windows: [String: AuctionWindow] = [:]
    /// The backend's ledger as of its last snapshot.
    private(set) var ledger: BuyerLedger
    /// Updated once a second. Only small countdown views should read it.
    private(set) var now: Date {
        didSet { updateNowMinute() }
    }
    /// `now` cut down to the minute. Changes once a minute, so screen reader labels can read it
    /// without being rebuilt every second.
    private(set) var nowMinute: Date
    private(set) var isOnline: Bool
    /// When the connection dropped, or nil while online. The offline banner says it, so the buyer
    /// knows how long the app has been without the server.
    private(set) var offlineSince: Date?
    /// Lots with a request on its way. One at a time per lot.
    private(set) var inFlight: [String: BidRequest] = [:]
    /// A one-time message for the buyer (for example "Auctions restarted..."). Clear it with `dismissNotice()`.
    private(set) var notice: String?
    private(set) var events: [AuctionEvent] = []
    /// Each lot's phase, window, Buy now and reserve: what the inventory list filters and orders by.
    /// Replaced only when one of those changes, not on every bid or tick.
    private(set) var listFacts = ListValues<LotListFacts>()
    /// Each lot's current price, for the price sorts. Replaced when a price changes.
    private(set) var listPrices = ListValues<Int>()

    var networkProfile: NetworkProfile {
        didSet {
            conditions.profile = networkProfile
            savedSettings?.networkProfile = networkProfile
        }
    }
    #if DEBUG
    /// Test hook (Settings, Debug builds only): the next bid or Buy now fails as if the network dropped.
    /// It switches itself off once that request has been through. Arming it while a request is already
    /// in flight can fail that request, which is fine for a test hook.
    var failsNextRequest = false {
        didSet { conditions.failsNextRequest = failsNextRequest }
    }
    /// Test hook (Settings, Debug builds only): the app acts offline whatever the real connection does.
    var simulatesOffline = false {
        didSet { applyConnection() }
    }
    #endif
    /// Whether simulated dealers answer the buyer's bids. Saved in the ledger with the bids it
    /// applies to, and changed only through `resetDemo(rivalEnabled:)`.
    var rivalEnabled: Bool { ledger.rivalIsOn }

    // MARK: Plumbing

    @ObservationIgnored private let clock: any AuctionClock
    @ObservationIgnored private let network: any NetworkStatus
    @ObservationIgnored private let inventory: @Sendable () async throws -> [Vehicle]
    @ObservationIgnored private let backend: AuctionBackend
    @ObservationIgnored private let service: any AuctionService
    @ObservationIgnored private let conditions: NetworkConditions
    /// What the device's network says, before the Debug-only offline simulation is applied.
    @ObservationIgnored private var deviceIsOnline: Bool
    /// Where the network profile and the rival setting are remembered. Nil: nothing is saved (tests, previews).
    @ObservationIgnored private let savedSettings: SavedSettings?
    /// The profile "Reset demo auctions" goes back to: the launch argument's, or Realistic. Nil: reset leaves it alone.
    @ObservationIgnored private let defaultNetworkProfile: NetworkProfile?
    @ObservationIgnored private var schedule = AuctionSchedule(vehicles: [])
    @ObservationIgnored private var vehiclesByID: [String: Vehicle] = [:]
    /// One small observable box per lot. A view that reads a lot through `state(for:)` is redrawn only
    /// when that lot changes. The inventory list reads `listFacts` instead of every box.
    @ObservationIgnored private var lotBoxes: [String: LotBox] = [:]
    /// From the last snapshot adopted. A request carries the epoch it was sent in.
    @ObservationIgnored private var epoch = 0
    @ObservationIgnored private var revision = 0
    /// The time the lot boxes were last derived at.
    @ObservationIgnored private var refreshedAt: Date
    /// Set when `vehicles` was replaced, so the list facts are republished even if they look the same.
    @ObservationIgnored private var vehiclesReplaced = false
    /// The once-a-second loop. Visible so tests can wait for it to finish after `stop()`.
    @ObservationIgnored private(set) var tickTask: Task<Void, Never>?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// Whether a failed first load tries again by itself (see `RetryBackoff`). Off in unit tests unless asked for.
    @ObservationIgnored private let retriesFailedLoads: Bool
    /// The wait and the next try after a failed first load. Owned here, not by a view, so a view
    /// going away can't cancel the try. Visible so tests can wait for it.
    @ObservationIgnored private(set) var autoRetry: Task<Void, Never>?
    #if DEBUG
    /// Test hook (`-failFirstLoads N`): the first N loads fail as if the server didn't answer.
    @ObservationIgnored var forcedLoadFailures = 0
    #endif
    /// The refresh started when the connection came back, so tests can wait for it.
    @ObservationIgnored private(set) var reconnectRefresh: Task<Void, Never>?

    /// - Parameters:
    ///   - rivalEnabled: the preferred rival setting. A fresh or empty ledger takes it; a saved ledger
    ///     with bids keeps its own (see `LedgerStore.open`).
    ///   - inventory: where the vehicles come from. Also the offline fallback (see `load()`).
    ///   - ledgerWriter: how an accepted action is written to disk. Tests inject one that fails.
    ///   - serviceFactory: builds the service. The default is a `SimulatedAuctionService` using `networkProfile`.
    init(
        clock: any AuctionClock,
        ledgerStore: LedgerStore,
        network: any NetworkStatus,
        networkProfile: NetworkProfile = .realistic,
        rivalEnabled: Bool = true,
        resetLedger: Bool = false,
        savedSettings: SavedSettings? = nil,
        defaultNetworkProfile: NetworkProfile? = nil,
        inventory: @escaping @Sendable () async throws -> [Vehicle] = { try VehicleLoader.loadBundled() },
        ledgerWriter: (@Sendable (BuyerLedger) throws -> Void)? = nil,
        retriesFailedLoads: Bool = false,
        serviceFactory: ((ServiceDependencies) -> any AuctionService)? = nil
    ) {
        self.clock = clock
        self.retriesFailedLoads = retriesFailedLoads
        self.network = network
        self.savedSettings = savedSettings
        self.defaultNetworkProfile = defaultNetworkProfile
        self.inventory = inventory
        self.networkProfile = networkProfile
        isOnline = network.isOnline
        deviceIsOnline = network.isOnline
        offlineSince = network.isOnline ? nil : clock.now

        let launchTime = clock.now
        now = launchTime
        nowMinute = Self.minute(of: launchTime)
        refreshedAt = launchTime
        let opening = ledgerStore.open(now: launchTime, startEmpty: resetLedger, rivalEnabled: rivalEnabled)
        ledger = opening.ledger
        notice = opening.notice

        let backend = AuctionBackend(
            ledger: opening.ledger,
            needsSave: opening.needsSave,
            savingEnabled: opening.savingEnabled,
            clock: clock,
            write: ledgerWriter ?? { try ledgerStore.save($0) }
        )
        let conditions = NetworkConditions(profile: networkProfile, isOnline: network.isOnline)
        #if DEBUG
        let dependencies = ServiceDependencies(
            ledger: backend,
            clock: clock,
            profile: { conditions.profile },
            isOnline: { conditions.isOnline },
            takeForcedFailure: { conditions.takeForcedFailure() }
        )
        #else
        let dependencies = ServiceDependencies(
            ledger: backend,
            clock: clock,
            profile: { conditions.profile },
            isOnline: { conditions.isOnline }
        )
        #endif
        self.backend = backend
        self.conditions = conditions
        #if DEBUG
        service = serviceFactory?(dependencies) ?? SimulatedAuctionService(
            inventory: inventory,
            ledger: backend,
            clock: clock,
            profile: dependencies.profile,
            isOnline: dependencies.isOnline,
            takeForcedFailure: dependencies.takeForcedFailure,
            sparesFirstLoad: true
        )
        #else
        service = serviceFactory?(dependencies) ?? SimulatedAuctionService(
            inventory: inventory,
            ledger: backend,
            clock: clock,
            profile: dependencies.profile,
            isOnline: dependencies.isOnline,
            sparesFirstLoad: true
        )
        #endif

        network.onChange = { [weak self] online in self?.connectionChanged(online: online) }
    }

    // MARK: Lifecycle

    /// Starts the network monitor, the first load and the once-a-second tick. Safe to call twice.
    func start() {
        network.start()
        if loadTask == nil {
            loadTask = Task { [weak self] in await self?.load() }
        }
        guard tickTask == nil else { return }
        tickTask = Task { [weak self, clock] in
            while !Task.isCancelled {
                try? await clock.sleep(for: 1)
                guard !Task.isCancelled, let self else { return }
                self.tick()
            }
        }
    }

    func stop() {
        tickTask?.cancel()
        loadTask?.cancel()
        tickTask = nil
        loadTask = nil
        network.stop()
    }

    // MARK: Reading

    /// The lot as of the last tick (and as of any accepted request). Reading it only watches this one
    /// lot, so a change to another lot doesn't redraw the caller.
    func state(for vehicle: Vehicle) -> LotState {
        if let state = state(forVehicleID: vehicle.id) { return state }
        // Only a vehicle the store doesn't list gets here. Derived at the last refresh, not `now`,
        // so the caller isn't redrawn every second.
        return derive(vehicle, at: refreshedAt)
    }

    func state(forVehicleID id: String) -> LotState? {
        guard let box = lotBoxes[id] else {
            _ = vehicles // not loaded yet: be told when the list arrives
            return nil
        }
        return box.state
    }

    func vehicle(withID id: String) -> Vehicle? {
        _ = vehicles
        return vehiclesByID[id]
    }

    /// Takes every pending event. Call it from one root consumer only (for example the app shell):
    /// a second caller would take events the first one never sees.
    func drainEvents() -> [AuctionEvent] {
        let drained = events
        if !drained.isEmpty { events = [] }
        return drained
    }

    func dismissNotice() {
        notice = nil
    }

    // MARK: Loading

    /// Loads the inventory through the service. The first load shows `.loading`, then `.loaded` or
    /// `.failed`. If the device is offline on the first load, the bundled vehicles are used so the
    /// buyer still sees the lots (the offline banner explains the rest).
    ///
    /// The request runs in its own task, so cancelling the caller (a view's `.task` going away) can't
    /// turn into a failed load. A failed first load schedules the next try (see `RetryBackoff`).
    func load() async {
        autoRetry?.cancel()
        autoRetry = nil
        autoRetryDelay = nil
        loadState = .loading
        await backend.saveLaunchLedger()
        let forced = forcesLoadFailure()
        let outcome = await Task { [service, clock] () async -> LoadOutcome in
            if forced {
                try? await clock.sleep(for: 0.3)
                return .failed(.serverUnavailable)
            }
            do {
                return .loaded(try await service.loadInventory())
            } catch let error as AuctionServiceError {
                return .failed(error)
            } catch {
                return .failed(.serverUnavailable)
            }
        }.value
        switch outcome {
        case .loaded(let vehicles):
            await apply(vehicles)
            loaded()
        case .failed(.offline):
            if let bundled = try? await inventory() {
                await apply(bundled)
                loaded()
            } else {
                failed(.offline)
            }
        case .failed(let error):
            failed(error)
        }
    }

    /// Try again now after a failed first load. Cancels the automatic try that was waiting, and gives
    /// that try back, so tapping never leaves the buyer with fewer automatic tries (QA QM-02).
    func retry() async {
        guard loadState != .loading else { return }
        if autoRetryDelay != nil, automaticTriesUsed > 0 { automaticTriesUsed -= 1 }
        await load()
    }

    private enum LoadOutcome: Sendable {
        case loaded([Vehicle])
        case failed(AuctionServiceError)
    }

    private func loaded() {
        loadState = .loaded
        failedLoads = 0
        automaticTriesUsed = 0
        if firstLoadedAt == nil { firstLoadedAt = Date() }
    }

    private func failed(_ error: AuctionServiceError) {
        loadState = .failed(error)
        failedLoads += 1
        guard retriesFailedLoads, let delay = RetryBackoff.delay(afterFailures: automaticTriesUsed + 1) else { return }
        automaticTriesUsed += 1
        autoRetryDelay = delay
        autoRetry = Task { [weak self, clock] in
            do { try await clock.sleep(for: TimeInterval(delay)) } catch { return }
            guard !Task.isCancelled, let self, case .failed = self.loadState else { return }
            await self.load()
        }
    }

    private func forcesLoadFailure() -> Bool {
        #if DEBUG
        if forcedLoadFailures > 0 {
            forcedLoadFailures -= 1
            return true
        }
        #endif
        return false
    }

    /// Reloads the inventory (pull to refresh, or the connection came back). A failure keeps the
    /// current list and sets `refreshError`. If the first load never worked, this is `retry()`.
    func refresh() async {
        if vehicles.isEmpty, case .failed = loadState {
            await retry()
            return
        }
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        // Its own task, like `load()`: pull to refresh going away mustn't turn into a failed refresh.
        let outcome = await Task { [service] () async -> LoadOutcome in
            do {
                return .loaded(try await service.loadInventory())
            } catch let error as AuctionServiceError {
                return .failed(error)
            } catch {
                return .failed(.serverUnavailable)
            }
        }.value
        switch outcome {
        case .loaded(let vehicles):
            await apply(vehicles)
            refreshError = nil
        case .failed(let error):
            refreshError = error
        }
    }

    // MARK: Bidding

    /// Sends a bid. Runs to the end even if the caller is cancelled (a request that was sent can't
    /// be taken back). Never throws: the outcome says what happened.
    func placeBid(vehicleID: String, amount: Int) async -> BidOutcome {
        await submit(.bid(amount: amount), vehicleID: vehicleID)
    }

    func buyNow(vehicleID: String) async -> BidOutcome {
        await submit(.buyNow, vehicleID: vehicleID)
    }

    private func submit(_ request: BidRequest, vehicleID: String) async -> BidOutcome {
        guard inFlight[vehicleID] == nil else { return .failed(.requestInProgress) }
        inFlight[vehicleID] = request
        defer { inFlight[vehicleID] = nil }

        let service = service
        let backend = backend
        let sentIn = epoch
        // Its own task, so it runs to the end even if the caller is cancelled.
        let outcome = await Task<BidOutcome, Never> {
            await backend.willSend(vehicleID: vehicleID, epoch: sentIn)
            do {
                switch request {
                case .bid(let amount): return .placed(try await service.placeBid(vehicleID: vehicleID, amount: amount))
                case .buyNow: return .placed(try await service.buyNow(vehicleID: vehicleID))
                }
            } catch let error as AuctionServiceError {
                return .failed(error)
            } catch {
                return .failed(.serverUnavailable)
            }
        }.value

        var snapshot: AuctionBackend.Snapshot?
        if case .placed = outcome { snapshot = await backend.snapshot }
        var epochChanged = false
        // Ticks skip this lot while it is in flight, so its next change is judged here with the
        // request's result in the ledger, never without it.
        inFlight[vehicleID] = nil
        if let snapshot { epochChanged = adopt(snapshot) }
        // The backend judged it at a time at least as late as anything on screen.
        if case .placed(let receipt) = outcome, receipt.acceptedAt > now { now = receipt.acceptedAt }
        refreshStates(emitEvents: !epochChanged)
        // A requested failure is used up by the request that took it.
        #if DEBUG
        if failsNextRequest, !conditions.failsNextRequest { failsNextRequest = false }
        #endif
        return outcome
    }

    /// Starts over: a new anchor now and an empty ledger. No events. Pass `rivalEnabled` to switch
    /// the other bidders: rival replies are replayed, not saved, so the setting can only change
    /// together with an empty ledger. If the reset can't be saved, nothing changes, `notice` says so,
    /// and this returns false.
    @discardableResult
    func resetDemo(rivalEnabled: Bool? = nil) async -> Bool {
        do {
            adopt(try await backend.reset(rivalEnabled: rivalEnabled ?? self.rivalEnabled))
        } catch {
            notice = Self.restartFailedMessage
            return false
        }
        if let rivalEnabled {
            savedSettings?.rivalEnabled = rivalEnabled
        } else if let defaultNetworkProfile {
            // A plain reset also puts the simulated network back (QA Q3-01), so an Unreliable choice
            // made once doesn't stay for good. Switching Other bidders restarts too, but leaves it.
            networkProfile = defaultNetworkProfile
            savedSettings?.networkProfile = nil
        }
        now = clock.now
        notice = nil
        events = []
        refreshStates(emitEvents: false)
        return true
    }

    static let restartFailedMessage = "Couldn't restart the demo auctions on this device, so nothing changed."

    // MARK: The clock

    /// Moves `now` to the clock's time and publishes what changed. The tick task calls this once
    /// a second. Tests call it by hand after moving a manual clock.
    private func updateNowMinute() {
        let minute = Self.minute(of: now)
        if minute != nowMinute { nowMinute = minute }
    }

    private static func minute(of date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    func tick() {
        let time = clock.now
        if time != now { now = time }
        refreshStates(emitEvents: true)
    }

    // MARK: Inside

    /// Mirrors a backend snapshot, unless the store already has a newer one. Returns true when it
    /// came from a reset or re-anchor the store hadn't seen: the changes it brings are a fresh start,
    /// not news, so the caller refreshes without events.
    @discardableResult
    private func adopt(_ snapshot: AuctionBackend.Snapshot) -> Bool {
        guard snapshot.revision > revision else { return false }
        let epochChanged = snapshot.epoch != epoch
        revision = snapshot.revision
        epoch = snapshot.epoch
        let anchorMoved = snapshot.ledger.anchor != ledger.anchor
        ledger = snapshot.ledger
        if anchorMoved { windows = schedule.windows(anchor: ledger.anchor) }
        return epochChanged
    }

    private func apply(_ loaded: [Vehicle]) async {
        let schedule = AuctionSchedule(vehicles: loaded)
        var seen: Set<String> = []
        let scheduled = loaded.filter { schedule.starts[$0.id] != nil && seen.insert($0.id).inserted }
        let installed = await backend.install(scheduled, schedule: schedule)

        self.schedule = schedule
        vehicles = scheduled
        vehiclesByID = Dictionary(uniqueKeysWithValues: scheduled.map { ($0.id, $0) })
        vehiclesReplaced = true
        let epochChanged = adopt(installed.snapshot)
        if installed.reanchored {
            notice = installed.clearedBids ? "Auctions restarted. Your earlier bids were cleared." : "Auctions restarted."
        }
        windows = schedule.windows(anchor: ledger.anchor)
        now = clock.now
        // On the first load there are no earlier states, so nothing is announced. On a refresh, a
        // change since the last tick (a rival reply, a lot ending) is announced as usual.
        refreshStates(emitEvents: !epochChanged)
    }

    private func window(for vehicle: Vehicle) -> AuctionWindow {
        windows[vehicle.id] ?? AuctionWindow(startsAt: .distantPast, endsAt: .distantPast)
    }

    private func derive(_ vehicle: Vehicle, at time: Date) -> LotState {
        LotState.derive(
            vehicle: vehicle,
            window: window(for: vehicle),
            actions: ledger.actions(for: vehicle.id),
            rival: RivalBidder(isEnabled: rivalEnabled),
            now: time
        )
    }

    /// Recomputes every lot at `now`, updates only the lots that changed, and (when asked) turns the
    /// changes into events. The first look at a lot never produces an event.
    ///
    /// When announcing, a lot with a request in flight keeps its last state: the backend may already
    /// have accepted the request without the store knowing, and deriving the lot without it could
    /// announce the wrong ending. `submit` refreshes it once the result is in. A reset (no events)
    /// updates every lot, since an in-flight request is refused after it anyway.
    private func refreshStates(emitEvents: Bool) {
        refreshedAt = now
        var boxes: [String: LotBox] = [:]
        boxes.reserveCapacity(vehicles.count)
        var added: [AuctionEvent] = []
        var facts: [String: LotListFacts] = [:]
        var prices: [String: Int] = [:]
        for vehicle in vehicles {
            if emitEvents, inFlight[vehicle.id] != nil, let box = lotBoxes[vehicle.id] {
                boxes[vehicle.id] = box
                facts[vehicle.id] = LotListFacts(state: box.state, window: window(for: vehicle))
                prices[vehicle.id] = box.state.currentBid ?? box.state.startingBid
                continue
            }
            let new = derive(vehicle, at: now)
            facts[vehicle.id] = LotListFacts(state: new, window: window(for: vehicle))
            prices[vehicle.id] = new.currentBid ?? new.startingBid
            if let box = lotBoxes[vehicle.id] {
                if box.state != new {
                    if emitEvents { added += AuctionEvent.changes(from: box.state, to: new) }
                    box.state = new
                }
                boxes[vehicle.id] = box
            } else {
                boxes[vehicle.id] = LotBox(new)
            }
        }
        lotBoxes = boxes
        if !added.isEmpty { events = Array((events + added).suffix(200)) }
        if let next = listFacts.replaced(with: facts, force: vehiclesReplaced) { listFacts = next }
        if let next = listPrices.replaced(with: prices) { listPrices = next }
        vehiclesReplaced = false
    }

    private func connectionChanged(online: Bool) {
        deviceIsOnline = online
        applyConnection()
    }

    /// What the app treats as the connection: the device's, unless offline is being simulated.
    private func applyConnection() {
        #if DEBUG
        let online = deviceIsOnline && !simulatesOffline
        #else
        let online = deviceIsOnline
        #endif
        let wasOnline = isOnline
        isOnline = online
        conditions.isOnline = online
        if online { offlineSince = nil } else if wasOnline { offlineSince = clock.now }
        guard online, !wasOnline else { return }
        reconnectRefresh = Task { [weak self] in await self?.refresh() }
    }
}

/// The current state of one lot. Its own object so Observation tracks lots one by one.
@MainActor @Observable
private final class LotBox {
    var state: LotState

    init(_ state: LotState) {
        self.state = state
    }
}

extension AuctionStore {
    /// The app's real store, built from launch arguments.
    static func live(_ configuration: LaunchConfiguration = .current) -> AuctionStore {
        // Launch arguments win for that launch. Otherwise what Settings saved last time.
        let saved = SavedSettings()
        let store = AuctionStore(
            clock: configuration.fixedNow.map { FixedClock($0) } ?? SystemClock(),
            ledgerStore: LedgerStore(fileURL: LedgerStore.defaultFileURL(fixedClock: configuration.fixedNow != nil)),
            network: NetworkMonitor(),
            networkProfile: configuration.networkProfile ?? saved.networkProfile ?? .realistic,
            rivalEnabled: configuration.rivalEnabled ?? saved.rivalEnabled ?? true,
            resetLedger: configuration.resetLedger,
            savedSettings: saved,
            defaultNetworkProfile: configuration.networkProfile ?? .realistic,
            retriesFailedLoads: !configuration.noAutoRetry
        )
        #if DEBUG
        store.forcedLoadFailures = configuration.failFirstLoads
        #endif
        return store
    }
}

/// When a failed first load tries again by itself: 2, 4, 8 and 16 seconds after each failure, then
/// it waits for the buyer. Pure, so tests can check the steps.
enum RetryBackoff {
    static let automaticTries = 4

    /// Seconds to wait after the `failures`th failure in a row, or nil once it has tried enough.
    static func delay(afterFailures failures: Int) -> Int? {
        guard failures >= 1, failures <= automaticTries else { return nil }
        return 1 << failures
    }
}
