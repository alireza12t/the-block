import AuctionKit
import Foundation
import Testing
@testable import TheBlock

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
        #expect(store.unscheduled.isEmpty)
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
        let store = world.makeStore(profile: .realistic)
        await store.load()
        let lot = try #require(store.liveLot())
        world.network.set(online: false)
        let sleepsBefore = world.clock.sleeps.count

        let outcome = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)

        #expect(outcome == .failed(.offline))
        #expect(world.clock.sleeps.count == sleepsBefore)
        #expect(store.ledger.actions.isEmpty)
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

    // MARK: Events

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

        store.resetDemo()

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
        #expect(try world.savedLedger().actions.isEmpty)
    }

    // MARK: Damaged file

    @Test func damagedLedgerIsMovedAsideAndReplaced() async throws {
        let world = StoreWorld()
        let file = world.ledgerStore.fileURL
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ not a ledger".utf8).write(to: file)

        let store = world.makeStore()

        let names = try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path)
        let damaged = try #require(names.first { $0.hasPrefix("ledger-damaged-") && $0.hasSuffix(".json") })
        let moved = try Data(contentsOf: file.deletingLastPathComponent().appendingPathComponent(damaged))
        #expect(String(decoding: moved, as: UTF8.self) == "{ not a ledger")
        #expect(store.ledger.actions.isEmpty)
        #expect(try world.savedLedger() == store.ledger)
        #expect(store.notice != nil)
    }
}
