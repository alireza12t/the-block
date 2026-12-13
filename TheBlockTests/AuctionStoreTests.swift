import AuctionKit
import Foundation
import Observation
import Testing
@testable import TheBlock

/// Hands each bid to the backend, then runs `afterArrival` before the answer reaches the store,
/// so a test can act in that gap.
private struct ArrivalHookService: AuctionService {
    let dependencies: AuctionStore.ServiceDependencies
    let afterArrival: @Sendable () async -> Void

    func loadInventory() async throws -> [Vehicle] { try VehicleLoader.loadBundled() }

    func placeBid(vehicleID: String, amount: Int) async throws -> BidReceipt {
        let result = await dependencies.ledger.receive(.bid(amount: amount), vehicleID: vehicleID, at: dependencies.clock.now)
        await afterArrival()
        return try result.get()
    }

    func buyNow(vehicleID: String) async throws -> BidReceipt {
        throw AuctionServiceError.serverUnavailable
    }
}

@MainActor
struct AuctionStoreTests {
    // MARK: Loading

    @Test func loadsTheBundledInventory() async {
        let world = StoreWorld()
        let store = world.makeStore()
        #expect(store.loadState == .loading)
        await store.load()
        #expect(store.loadState == .loaded)
        #expect(store.vehicles.count == 200)
        // Measured in the plan: 30 lots live at the anchor.
        let live = store.vehicles.filter { store.state(for: $0).phase.kind == .live }
        #expect(live.count == 30)
    }

    @Test func aFailedFirstLoadCanBeRetried() async throws {
        let world = StoreWorld()
        let all = try VehicleLoader.loadBundled()
        let store = world.makeStore { _ in FlakyInventoryService(vehicles: all, failingFirst: 1) }
        await store.load()
        #expect(store.loadState == .failed(.serverUnavailable))
        #expect(store.vehicles.isEmpty)
        await store.retry()
        #expect(store.loadState == .loaded)
        #expect(store.vehicles.count == 200)
    }

    @Test func aFailedFirstLoadTriesAgainByItself() async throws {
        let world = StoreWorld()
        let all = try VehicleLoader.loadBundled()
        let service = FlakyInventoryService(vehicles: all, failingFirst: 1)
        let store = world.makeStore(serviceFactory: { _ in service }, retriesFailedLoads: true)
        await store.load()
        #expect(store.loadState == .failed(.serverUnavailable))
        #expect(store.failedLoads == 1)
        #expect(store.autoRetryDelay == 2)
        // The store waits on its own clock and tries again. No view is involved.
        await store.autoRetry?.value
        #expect(world.clock.sleeps.contains(2))
        #expect(store.loadState == .loaded)
        #expect(store.vehicles.count == 200)
        #expect(store.failedLoads == 0)
        #expect(store.autoRetryDelay == nil)
        #expect(await service.loads == 2)
    }

    @Test func automaticTriesBackOffThenStop() async throws {
        let world = StoreWorld()
        let all = try VehicleLoader.loadBundled()
        let service = FlakyInventoryService(vehicles: all, failingFirst: 10)
        let store = world.makeStore(serviceFactory: { _ in service }, retriesFailedLoads: true)
        await store.load()
        var delays: [Int] = []
        while let delay = store.autoRetryDelay {
            delays.append(delay)
            await store.autoRetry?.value
        }
        #expect(delays == [2, 4, 8, 16])
        #expect(store.failedLoads == 5)
        #expect(await service.loads == 5)
        // It waits for the buyer now. Retry still works.
        #expect(store.loadState == .failed(.serverUnavailable))
    }

    /// QA QM-02: tapping Retry now doesn't use up the automatic tries. The tap takes the place of
    /// the try it cancelled, so the next wait is the same, not longer.
    @Test func retryTapsDoNotUseUpTheAutomaticTries() async throws {
        let world = StoreWorld()
        let all = try VehicleLoader.loadBundled()
        let service = FlakyInventoryService(vehicles: all, failingFirst: 10)
        let store = world.makeStore(serviceFactory: { _ in service }, retriesFailedLoads: true)
        await store.load()
        #expect(store.autoRetryDelay == 2)
        for _ in 0..<3 {
            await store.retry()
            #expect(store.autoRetryDelay == 2)
            #expect(store.automaticTriesUsed == 1)
        }
        #expect(store.failedLoads == 4)
        var delays: [Int] = []
        while let delay = store.autoRetryDelay {
            delays.append(delay)
            await store.autoRetry?.value
        }
        #expect(delays == [2, 4, 8, 16])
        #expect(store.stoppedRetryingByItself)
        #expect(await service.loads == 8)
    }

    /// QA Q3-01: the first load never takes the simulated network's random failure, so the demo
    /// opens on the list even with Unreliable. (Without the fix 20 tries would fail about 20 times in 3.)
    @Test func theFirstLoadIsSparedTheRandomFailure() async {
        for _ in 0..<20 {
            let world = StoreWorld()
            let store = world.makeStore(profile: .unreliable)
            await store.load()
            #expect(store.loadState == .loaded)
        }
    }

    /// QA Q3-01: a plain reset puts the network profile back to the default and forgets the saved one.
    /// Switching Other bidders restarts too, but leaves the profile alone.
    @Test func resetPutsTheNetworkProfileBack() async throws {
        let suite = "TheBlockTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let saved = SavedSettings(defaults: defaults)
        let world = StoreWorld()
        let store = AuctionStore(
            clock: world.clock,
            ledgerStore: world.ledgerStore,
            network: world.network,
            networkProfile: .instant,
            rivalEnabled: false,
            savedSettings: saved,
            defaultNetworkProfile: .instant
        )
        await store.load()
        store.networkProfile = .unreliable
        #expect(saved.networkProfile == .unreliable)
        await store.resetDemo(rivalEnabled: true)
        #expect(store.networkProfile == .unreliable)
        await store.resetDemo()
        #expect(store.networkProfile == .instant)
        #expect(saved.networkProfile == nil)
    }

    @Test func cancellingTheCallerDoesNotFailTheLoad() async throws {
        let world = StoreWorld()
        let all = try VehicleLoader.loadBundled()
        let service = GatedInventoryService(vehicles: all)
        await service.gate.close()
        let store = world.makeStore(serviceFactory: { _ in service })
        // A view's `.task` that starts the load and then goes away.
        let caller = Task { await store.load() }
        while await service.gate.waiting == 0 { await Task.yield() }
        caller.cancel()
        await service.gate.open()
        await caller.value
        #expect(store.loadState == .loaded)
        #expect(store.vehicles.count == 200)
        #expect(store.failedLoads == 0)
    }

    @Test func offlineFirstLoadStillShowsTheBundledLots() async {
        let world = StoreWorld(online: false)
        let store = world.makeStore()
        await store.load()
        #expect(store.isOnline == false)
        #expect(store.loadState == .loaded)
        #expect(store.vehicles.count == 200)
    }

    @Test func aFailedRefreshKeepsTheList() async throws {
        let world = StoreWorld()
        let all = try VehicleLoader.loadBundled()
        let store = world.makeStore { _ in FlakyInventoryService(vehicles: all, failingAfter: 1) }
        await store.load()
        await store.refresh()
        #expect(store.refreshError == .serverUnavailable)
        #expect(store.loadState == .loaded)
        #expect(store.vehicles.count == 200)
    }

    @Test func comingBackOnlineRefreshesOnce() async throws {
        let world = StoreWorld()
        let all = try VehicleLoader.loadBundled()
        let service = FlakyInventoryService(vehicles: all)
        let store = world.makeStore { _ in service }
        await store.load()
        #expect(await service.loads == 1)
        world.network.set(online: false)
        #expect(store.isOnline == false)
        world.network.set(online: true)
        await store.reconnectRefresh?.value
        #expect(store.isOnline)
        #expect(await service.loads == 2)
    }

    @Test func theStoreRemembersWhenTheConnectionDropped() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        #expect(store.offlineSince == nil)
        world.clock.advance(by: 90)
        world.network.set(online: false)
        #expect(store.offlineSince == StoreWorld.launchTime.addingTimeInterval(90))
        // Still offline a minute later: the time it dropped stays the same.
        world.clock.advance(by: 60)
        world.network.set(online: false)
        #expect(store.offlineSince == StoreWorld.launchTime.addingTimeInterval(90))
        world.network.set(online: true)
        await store.reconnectRefresh?.value
        #expect(store.offlineSince == nil)
    }

    @Test func launchingOfflineCountsFromLaunch() {
        let world = StoreWorld(online: false)
        let store = world.makeStore()
        #expect(store.offlineSince == StoreWorld.launchTime)
    }

    // MARK: Bidding and saving

    @Test func placingABidWorksAndIsSaved() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let lot = try #require(store.liveLot())
        let minimum = store.state(for: lot).minimumNextBid

        let outcome = await store.placeBid(vehicleID: lot.id, amount: minimum)

        guard case .placed(let receipt) = outcome else { Issue.record("expected placed, got \(outcome)"); return }
        #expect(receipt.acceptedAt == world.clock.now)
        let state = store.state(for: lot)
        #expect(state.leader == .buyer)
        #expect(state.currentBid == minimum)
        #expect(state.buyerInvolved)
        #expect(store.inFlight.isEmpty)
        #expect(try world.savedLedger().actions == [.bid(vehicleID: lot.id, amount: minimum, at: world.clock.now)])
    }

    @Test func relaunchRestoresTheBid() async throws {
        let world = StoreWorld()
        let first = world.makeStore()
        await first.load()
        let lot = try #require(first.liveLot())
        let minimum = first.state(for: lot).minimumNextBid
        _ = await first.placeBid(vehicleID: lot.id, amount: minimum)
        world.clock.advance(by: 60)

        let second = world.makeStore()
        await second.load()
        #expect(second.ledger == first.ledger)
        let state = second.state(for: lot)
        #expect(state.leader == .buyer)
        #expect(state.currentBid == minimum)
        #expect(second.notice == nil)
    }

    @Test func buyNowIsSavedAndEndsTheLot() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let lot = try #require(store.vehicles.first { store.state(for: $0).buyNowAvailable })
        let outcome = await store.buyNow(vehicleID: lot.id)
        guard case .placed = outcome else { Issue.record("expected placed, got \(outcome)"); return }
        #expect(store.state(for: lot).isBought)
        #expect(try world.savedLedger().actions == [.buyNow(vehicleID: lot.id, at: world.clock.now)])
    }

    @Test func theRulesAreCheckedWhenTheRequestArrives() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let lot = try #require(store.liveLot())
        let minimum = store.state(for: lot).minimumNextBid
        _ = await store.placeBid(vehicleID: lot.id, amount: minimum)
        let saved = try world.savedLedger()

        let again = await store.placeBid(vehicleID: lot.id, amount: minimum + 100)

        #expect(again == .failed(.bidRejected(.alreadyLeading)))
        #expect(try world.savedLedger() == saved)
    }

    @Test func offlineBidFailsAtOnceAndChangesNothing() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        store.networkProfile = .realistic
        let lot = try #require(store.liveLot())
        world.network.set(online: false)
        let sleepsBefore = world.clock.sleeps.count

        let outcome = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)

        #expect(outcome == .failed(.offline))
        #expect(world.clock.sleeps.count == sleepsBefore)
        #expect(store.ledger.actions.isEmpty)
    }

    // MARK: Test switches (Settings, Debug builds)

    @Test func failTheNextRequestFailsOneBidThenSwitchesItselfOff() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let lot = try #require(store.liveLot())
        store.failsNextRequest = true

        // A refresh in between is not a bid, so it leaves the switch on.
        await store.refresh()
        #expect(store.failsNextRequest)

        let before = store.ledger
        let failed = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        guard case .failed(let error) = failed else { Issue.record("expected a failure, got \(failed)"); return }
        #expect(error.isNetworkFailure)
        #expect(store.ledger == before)
        #expect(try world.savedLedger() == before)
        #expect(!store.failsNextRequest, "the switch clears itself once a request used it")

        let placed = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        guard case .placed = placed else { Issue.record("expected the next bid to go through, got \(placed)"); return }
    }

    @Test func failTheNextRequestAlsoFailsBuyNow() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let lot = try #require(store.vehicles.first { vehicle in
            let state = store.state(for: vehicle)
            if case .live = state.phase { return state.buyNowAvailable && state.leader != .buyer }
            return false
        })
        store.failsNextRequest = true

        let failed = await store.buyNow(vehicleID: lot.id)
        guard case .failed(let error) = failed else { Issue.record("expected a failure, got \(failed)"); return }
        #expect(error.isNetworkFailure)
        #expect(store.ledger.actions.isEmpty)
        #expect(!store.failsNextRequest)
    }

    @Test func simulateOfflineActsOfflineWithoutTouchingTheRealConnection() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let lot = try #require(store.liveLot())
        #expect(store.isOnline)

        store.simulatesOffline = true

        #expect(!store.isOnline)
        #expect(world.network.isOnline, "the real connection is left alone")
        let outcome = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        #expect(outcome == .failed(.offline))
        #expect(store.ledger.actions.isEmpty)

        store.simulatesOffline = false
        #expect(store.isOnline)
        await store.reconnectRefresh?.value
        let placed = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        guard case .placed = placed else { Issue.record("expected the bid to go through, got \(placed)"); return }
    }

    @Test func simulateOfflineDoesNotHideARealOutage() async {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()

        world.network.set(online: false)
        store.simulatesOffline = true
        store.simulatesOffline = false
        #expect(!store.isOnline, "the device is still offline")

        world.network.set(online: true)
        #expect(store.isOnline)
        // And a real drop while simulating stays offline when the real connection returns.
        store.simulatesOffline = true
        world.network.set(online: false)
        world.network.set(online: true)
        #expect(!store.isOnline)
    }

    @Test func aFailedBidLeavesTheLedgerAlone() async throws {
        let world = StoreWorld()
        let store = world.makeStore(profile: .instant) { deps in
            SimulatedAuctionService(
                inventory: { try VehicleLoader.loadBundled() },
                ledger: deps.ledger,
                clock: deps.clock,
                profile: deps.profile,
                isOnline: deps.isOnline,
                random: SeededRandomNumberGenerator(seed: 11)
            )
        }
        await store.load()
        store.networkProfile = .unreliable
        let lots = store.vehicles.filter { vehicle in
            let state = store.state(for: vehicle)
            if case .live = state.phase { return state.minimumNextBid < (vehicle.buyNowPrice ?? .max) }
            return false
        }
        var failures = 0
        var successes = 0
        for lot in lots.prefix(24) {
            let before = store.ledger
            let outcome = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
            switch outcome {
            case .placed:
                successes += 1
                #expect(store.ledger.actions.count == before.actions.count + 1)
            case .failed(let error):
                failures += 1
                #expect(error.isNetworkFailure)
                #expect(store.ledger == before)
                #expect(try world.savedLedger() == before)
            }
        }
        #expect(failures > 0)
        #expect(successes > 0)
    }

    @Test func aSecondRequestOnTheSameLotIsRefused() async throws {
        let world = StoreWorld()
        let gate = Gate()
        let store = world.makeStore { _ in GatedService(gate: gate) }
        await store.load()
        let lot = try #require(store.liveLot())
        await gate.close()

        let first = Task { await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid) }
        await waitUntil { store.inFlight[lot.id] != nil }
        #expect(store.inFlight[lot.id] != nil)

        #expect(await store.buyNow(vehicleID: lot.id) == .failed(.requestInProgress))
        #expect(store.inFlight[lot.id] != nil, "the refused request must not clear the one still on its way")

        await gate.open()
        #expect(await first.value == .failed(.serverUnavailable))
        #expect(store.inFlight.isEmpty)
    }

    @Test func aBidInFlightDuringAResetIsRefusedAndNothingIsSaved() async throws {
        let world = StoreWorld()
        let gate = Gate()
        let store = world.makeStore(profile: .fast) { deps in
            SimulatedAuctionService(
                inventory: { try VehicleLoader.loadBundled() },
                ledger: deps.ledger,
                clock: GatedClock(base: world.clock, gate: gate),
                profile: deps.profile,
                isOnline: deps.isOnline,
                random: SeededRandomNumberGenerator(seed: 4)
            )
        }
        await store.load()
        let lot = try #require(store.liveLot())
        let minimum = store.state(for: lot).minimumNextBid
        await gate.close()

        let bid = Task { await store.placeBid(vehicleID: lot.id, amount: minimum) }
        while await gate.waiting == 0 { await Task.yield() }
        await store.resetDemo()
        await gate.open()

        #expect(await bid.value == .failed(.auctionsRestarted))
        #expect(store.ledger.actions.isEmpty)
        #expect(try world.savedLedger().actions.isEmpty)
        #expect(store.state(for: lot).buyerHighestBid == nil)

        // After the reset, bidding works again.
        let again = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        guard case .placed = again else { Issue.record("expected placed, got \(again)"); return }
    }

    @Test func aFailedWriteMeansTheBidIsNotAccepted() async throws {
        struct DiskFull: Error {}
        let world = StoreWorld()
        let store = world.makeStore(ledgerWriter: { ledger in
            if !ledger.actions.isEmpty { throw DiskFull() }
        })
        await store.load()
        let lot = try #require(store.liveLot())

        let outcome = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)

        #expect(outcome == .failed(.couldNotSave))
        #expect(store.ledger.actions.isEmpty)
        #expect(store.state(for: lot).leader != .buyer)
    }

    @Test func theSavedTimeIsNeverBehindWhatTheScreensShow() async throws {
        let world = StoreWorld()
        // The service's clock runs half a second behind the store's, as if a tick had just run.
        let late = ManualClock(now: world.clock.now.addingTimeInterval(-0.5))
        let store = world.makeStore { deps in
            SimulatedAuctionService(
                inventory: { try VehicleLoader.loadBundled() }, ledger: deps.ledger, clock: late,
                profile: { .instant }, isOnline: deps.isOnline
            )
        }
        await store.load()
        store.tick()
        let lot = try #require(store.liveLot())
        guard case .placed(let receipt) = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid) else {
            Issue.record("expected placed"); return
        }
        #expect(receipt.acceptedAt == world.clock.now)
        #expect(store.now == world.clock.now)
    }

    // MARK: Ticking

    @Test func startRunsTheTickAndStopEndsIt() async throws {
        let clock = StepClock(now: StoreWorld.launchTime)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("TheBlockTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = AuctionStore(
            clock: clock,
            ledgerStore: LedgerStore(fileURL: folder.appendingPathComponent("ledger.json")),
            network: FakeNetwork(),
            networkProfile: .instant,
            rivalEnabled: false
        )
        let launch = store.now

        store.start()
        store.start()
        await waitUntil { store.loadState == .loaded && store.now >= launch.addingTimeInterval(3) }
        #expect(store.loadState == .loaded)
        #expect(store.now >= launch.addingTimeInterval(3))

        let ticking = try #require(store.tickTask)
        store.stop()
        #expect(store.tickTask == nil)
        // The loop notices the cancel and returns. A tick that was already asleep may land once first.
        await ticking.value
        let stopped = store.now
        await Task.yield()
        #expect(store.now == stopped)
    }

    // MARK: One lot at a time

    @Test func changingOneLotOnlyNotifiesViewsReadingThatLot() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let lots = store.vehicles.filter { vehicle in
            let state = store.state(for: vehicle)
            if case .live = state.phase { return state.minimumNextBid < (vehicle.buyNowPrice ?? .max) }
            return false
        }
        let watched = try #require(lots.first)
        let other = try #require(lots.dropFirst().first)

        let watchedChanged = Flag()
        withObservationTracking { _ = store.state(for: watched) } onChange: { watchedChanged.set() }

        _ = await store.placeBid(vehicleID: other.id, amount: store.state(for: other).minimumNextBid)
        #expect(!watchedChanged.isSet, "another lot's bid must not redraw this row")

        _ = await store.placeBid(vehicleID: watched.id, amount: store.state(for: watched).minimumNextBid)
        #expect(watchedChanged.isSet)
    }

    @Test func theListFactsOnlyChangeWhenMembershipOrOrderCan() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        // No reserve and no Buy now: a bid changes the price and the leader, nothing the list filters on.
        let lot = try #require(store.vehicles.first { vehicle in
            guard vehicle.reservePrice == nil, vehicle.buyNowPrice == nil else { return false }
            if case .live = store.state(for: vehicle).phase { return true }
            return false
        })

        let factsChanged = Flag()
        let pricesChanged = Flag()
        withObservationTracking { _ = store.listFacts } onChange: { factsChanged.set() }
        withObservationTracking { _ = store.listPrices } onChange: { pricesChanged.set() }
        // A step above the minimum, so the price moves even on a lot with no bids yet.
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid + 100)
        #expect(store.state(for: lot).leader == .buyer)
        #expect(!factsChanged.isSet, "a bid that moves no lot between lists must not re-filter the list")
        #expect(pricesChanged.isSet)

        // The plan says 3 lots end within 10 minutes of the anchor.
        world.clock.advance(by: 10 * 60)
        store.tick()
        #expect(factsChanged.isSet)
    }

    // MARK: Events

    @Test func aTickWhileTheAnswerIsOnItsWayCantAnnounceTheWrongEnding() async throws {
        let world = StoreWorld()
        let clock = world.clock
        let opened = Recorded<AuctionStore>()
        // The bid is accepted a second before the end. Before the store hears back, the lot ends and a tick runs.
        let store = world.makeStore { dependencies in
            ArrivalHookService(dependencies: dependencies) { @MainActor in
                clock.advance(by: 2)
                opened.values[0].tick()
            }
        }
        opened.values.append(store)
        await store.load()
        let lot = try #require(store.liveLot())
        let endsAt = try #require(store.windows[lot.id]).endsAt
        clock.set(endsAt.addingTimeInterval(-1))
        store.tick()
        _ = store.drainEvents()
        let amount = store.state(for: lot).minimumNextBid

        guard case .placed = await store.placeBid(vehicleID: lot.id, amount: amount) else { Issue.record("expected placed"); return }

        let ended = store.state(for: lot)
        #expect(ended.buyerHighestBid == amount)
        #expect(ended.outcome == .won || ended.outcome == .reserveNotMet)
        let announced = store.drainEvents().filter { if case .phaseChanged(lot.id, _, _) = $0 { true } else { false } }
        #expect(announced == [.phaseChanged(vehicleID: lot.id, from: .live, to: ended.phase)], "one ending, with the buyer's bid in it")
    }

    @Test func aResetLandingBeforeTheAnswerAnnouncesNothing() async throws {
        let world = StoreWorld()
        let clock = world.clock
        // The bid is accepted, then the auctions restart a day later before the store hears back.
        let store = world.makeStore { dependencies in
            ArrivalHookService(dependencies: dependencies) {
                clock.advance(by: 24 * 3_600)
                _ = try? await (dependencies.ledger as? AuctionBackend)?.reset(rivalEnabled: false)
            }
        }
        await store.load()
        let lot = try #require(store.liveLot())

        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)

        #expect(store.ledger.actions.isEmpty)
        #expect(!store.rivalEnabled)
        #expect(store.drainEvents().isEmpty, "a restart moves every lot, and none of it is news")
    }

    @Test func outbidIsReportedOnceAndNeverAtLaunch() async throws {
        let world = StoreWorld()
        let store = world.makeStore(rival: true)
        await store.load()
        let lot = try #require(store.liveLot(rivalAnswers: true))
        let minimum = store.state(for: lot).minimumNextBid
        _ = await store.placeBid(vehicleID: lot.id, amount: minimum)
        #expect(store.drainEvents().isEmpty)

        // The rival answers 4 to 10 seconds later.
        world.clock.advance(by: 11)
        store.tick()
        let outbids = store.drainEvents().filter { $0 == .outbid(vehicleID: lot.id, currentBid: minimum + 100) }
        #expect(outbids.count == 1)
        #expect(store.state(for: lot).leader == .otherDealer)

        world.clock.advance(by: 5)
        store.tick()
        #expect(!store.drainEvents().contains { if case .outbid = $0 { true } else { false } })

        // A relaunch after the reply starts from the outbid state without announcing it.
        let relaunched = world.makeStore(rival: true)
        await relaunched.load()
        relaunched.tick()
        #expect(relaunched.drainEvents().isEmpty)
        #expect(relaunched.state(for: lot).leader == .otherDealer)
    }

    @Test func aRefreshDoesNotSwallowAnOutbid() async throws {
        let world = StoreWorld()
        let store = world.makeStore(rival: true)
        await store.load()
        let lot = try #require(store.liveLot(rivalAnswers: true))
        let minimum = store.state(for: lot).minimumNextBid
        _ = await store.placeBid(vehicleID: lot.id, amount: minimum)

        // The rival replies, and the next thing to happen is a pull to refresh, not a tick.
        world.clock.advance(by: 11)
        await store.refresh()

        let outbids = store.drainEvents().filter { $0 == .outbid(vehicleID: lot.id, currentBid: minimum + 100) }
        #expect(outbids.count == 1)
    }

    @Test func lotsMovingBetweenListsAreReported() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        // The plan says 3 lots end within 10 minutes of the anchor.
        world.clock.advance(by: 10 * 60)
        store.tick()
        let moved = store.drainEvents().filter { if case .phaseChanged(_, .live, .ended) = $0 { true } else { false } }
        #expect(moved.count >= 3)
        store.tick()
        #expect(store.drainEvents().isEmpty, "a second tick at the same time says nothing new")
    }

    // MARK: Reset and re-anchor

    @Test func resetClearsBidsAndReAnchors() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let lot = try #require(store.liveLot())
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        world.clock.advance(by: 3_600)
        store.tick()

        await store.resetDemo()

        #expect(store.ledger.actions.isEmpty)
        #expect(store.ledger.anchor == world.clock.now)
        #expect(store.state(for: lot).buyerHighestBid == nil)
        #expect(store.drainEvents().isEmpty)
        #expect(store.notice == nil)
        let saved = try world.savedLedger()
        #expect(saved.actions.isEmpty)
        #expect(saved.anchor == world.clock.now)
        // Back to the measured mix: 30 live.
        #expect(store.vehicles.filter { store.state(for: $0).phase.kind == .live }.count == 30)
    }

    @Test func theRivalSettingOnlyChangesWithARestart() async throws {
        let world = StoreWorld()
        let store = world.makeStore(rival: true)
        await store.load()
        let lot = try #require(store.liveLot(rivalAnswers: true))
        let seed = store.state(for: lot)
        _ = await store.placeBid(vehicleID: lot.id, amount: seed.minimumNextBid)
        world.clock.advance(by: 11)
        store.tick()
        #expect(store.state(for: lot).leader == .otherDealer)

        // `rivalEnabled` has no setter of its own: the only way to switch it also clears the bids,
        // so the rival's earlier replies can't vanish from a history that is still on screen.
        await store.resetDemo(rivalEnabled: false)

        #expect(store.rivalEnabled == false)
        #expect(store.ledger.actions.isEmpty)
        #expect(try world.savedLedger().actions.isEmpty)
        let after = store.state(for: lot)
        #expect(after.buyerHighestBid == nil)
        #expect(after.currentBid == seed.currentBid)
    }

    @Test func aResetThatCantBeSavedChangesNothingAndSaysSo() async throws {
        struct DiskFull: Error {}
        let world = StoreWorld()
        let diskFull = Flag()
        let file = world.ledgerStore
        let store = world.makeStore(rival: true, ledgerWriter: { ledger in
            if diskFull.isSet { throw DiskFull() }
            try file.save(ledger)
        })
        await store.load()
        let lot = try #require(store.liveLot(rivalAnswers: true))
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        let before = store.ledger
        diskFull.set()

        let restarted = await store.resetDemo(rivalEnabled: false)

        #expect(!restarted)
        #expect(store.notice == "Couldn't restart the demo auctions on this device, so nothing changed.")
        #expect(store.rivalEnabled, "the rival can't change while the bids are still there")
        #expect(store.ledger == before)
        #expect(try world.savedLedger() == before)
        #expect(store.state(for: lot).leader == .buyer)
    }

    @Test func aLaunchSettingDoesNotReplaySavedBidsUnderTheOtherRival() async throws {
        let world = StoreWorld()
        let first = world.makeStore(rival: true)
        await first.load()
        let lot = try #require(first.liveLot(rivalAnswers: true))
        _ = await first.placeBid(vehicleID: lot.id, amount: first.state(for: lot).minimumNextBid)

        // Like `-rival off` without `-resetLedger`: the saved bids keep the setting they were made under.
        let second = world.makeStore(rival: false)
        await second.load()
        #expect(second.rivalEnabled)
        #expect(second.ledger == first.ledger)

        // With no bids saved, the launch setting applies.
        let fresh = StoreWorld()
        let empty = fresh.makeStore(rival: true)
        await empty.load()
        let relaunched = fresh.makeStore(rival: false)
        await relaunched.load()
        #expect(!relaunched.rivalEnabled)
        #expect(try fresh.savedLedger().rivalEnabled == false)
    }

    @Test func launchWithNothingLiveReAnchorsWithANotice() async throws {
        let world = StoreWorld()
        let old = world.clock.now.addingTimeInterval(-30 * 24 * 3_600)
        let bid = BuyerAction.bid(vehicleID: "A-0001", amount: 20_000, at: old)
        try world.ledgerStore.save(BuyerLedger(anchor: old, actions: [bid]))

        let store = world.makeStore()
        await store.load()

        #expect(store.notice == "Auctions restarted. Your earlier bids were cleared.")
        #expect(store.ledger.actions.isEmpty)
        #expect(store.ledger.anchor == world.clock.now)
        #expect(try world.savedLedger().anchor == world.clock.now)
        #expect(store.drainEvents().isEmpty)
        store.dismissNotice()
        #expect(store.notice == nil)
    }

    @Test func launchWithLotsStillLiveKeepsTheLedger() async throws {
        let world = StoreWorld()
        let anchor = world.clock.now.addingTimeInterval(-3_600)
        try world.ledgerStore.save(BuyerLedger(anchor: anchor))
        let store = world.makeStore()
        await store.load()
        #expect(store.ledger.anchor == anchor)
        #expect(store.notice == nil)
    }

    @Test func resetLedgerArgumentStartsEmpty() async throws {
        let world = StoreWorld()
        let first = world.makeStore()
        await first.load()
        let lot = try #require(first.liveLot())
        _ = await first.placeBid(vehicleID: lot.id, amount: first.state(for: lot).minimumNextBid)

        let second = world.makeStore(resetLedger: true)
        #expect(second.ledger.actions.isEmpty)
        // The backend writes the fresh ledger when the first load hands it the lots.
        await second.load()
        #expect(try world.savedLedger().actions.isEmpty)
    }

    // MARK: Damaged file

    @Test func damagedLedgerIsMovedAsideAndReplaced() async throws {
        let world = StoreWorld()
        let file = world.ledgerStore.fileURL
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ not a ledger".utf8).write(to: file)

        let store = world.makeStore()
        await store.load()

        let names = try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path)
        let damaged = try #require(names.first { $0.hasPrefix("ledger-damaged-") && $0.hasSuffix(".json") })
        let moved = try Data(contentsOf: file.deletingLastPathComponent().appendingPathComponent(damaged))
        #expect(String(decoding: moved, as: UTF8.self) == "{ not a ledger")
        #expect(store.ledger.actions.isEmpty)
        #expect(try world.savedLedger() == store.ledger)
        #expect(store.notice != nil)
    }

    @Test func aDamagedFileThatCantBeMovedIsNotOverwritten() async throws {
        let world = StoreWorld()
        let file = world.ledgerStore.fileURL
        let folder = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{ not a ledger".utf8).write(to: file)
        // A folder nobody can write to: the file can be read but not renamed.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }

        let store = world.makeStore()
        await store.load()
        #expect(store.notice?.contains("won't be saved") == true)
        let lot = try #require(store.liveLot())
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        await store.resetDemo()

        #expect(try String(contentsOf: file, encoding: .utf8) == "{ not a ledger")
    }

    @Test func anUnreadableFileIsLeftAloneAndNotMoved() async throws {
        let world = StoreWorld()
        let file = world.ledgerStore.fileURL
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let ledger = BuyerLedger(anchor: world.clock.now, actions: [.bid(vehicleID: "A-0001", amount: 20_000, at: world.clock.now)])
        try world.ledgerStore.save(ledger)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path) }

        let store = world.makeStore()
        await store.load()
        #expect(store.notice?.contains("won't be saved") == true)
        await store.resetDemo()

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        #expect(try world.savedLedger() == ledger, "the unreadable file must not be replaced")
        let names = try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path)
        #expect(!names.contains { $0.hasPrefix("ledger-damaged-") })
    }
}
