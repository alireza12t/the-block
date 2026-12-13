import AuctionKit
import Foundation
import Testing
@testable import TheBlock

/// Replies to every request with the same error, after any gate.
private struct RejectingService: AuctionService {
    let error: AuctionServiceError

    func loadInventory() async throws -> [Vehicle] { try VehicleLoader.loadBundled() }
    func placeBid(vehicleID: String, amount: Int) async throws -> BidReceipt { throw error }
    func buyNow(vehicleID: String) async throws -> BidReceipt { throw error }
}

/// Lets the world move on by `delay` seconds, then hands the request to the ledger at that moment.
private struct SlowService: AuctionService {
    let dependencies: AuctionStore.ServiceDependencies
    let clock: ManualClock
    let delay: TimeInterval

    func loadInventory() async throws -> [Vehicle] { try VehicleLoader.loadBundled() }

    func placeBid(vehicleID: String, amount: Int) async throws -> BidReceipt {
        try await send(.bid(amount: amount), vehicleID: vehicleID)
    }

    func buyNow(vehicleID: String) async throws -> BidReceipt {
        try await send(.buyNow, vehicleID: vehicleID)
    }

    private func send(_ request: BidRequest, vehicleID: String) async throws -> BidReceipt {
        clock.advance(by: delay)
        switch await dependencies.ledger.receive(request, vehicleID: vehicleID, at: clock.now) {
        case .success(let receipt): return receipt
        case .failure(let error): throw error
        }
    }
}

@MainActor
struct BidFlowTests {
    private func loadedStore(_ world: StoreWorld, rival: Bool = false, error: AuctionServiceError? = nil) async -> AuctionStore {
        let store = world.makeStore(rival: rival) { dependencies in
            if let error { return RejectingService(error: error) }
            return SimulatedAuctionService(
                inventory: { try VehicleLoader.loadBundled() }, ledger: dependencies.ledger, clock: dependencies.clock,
                profile: dependencies.profile, isOnline: dependencies.isOnline
            )
        }
        await store.load()
        return store
    }

    private func buyNowLot(_ store: AuctionStore) -> Vehicle? {
        store.vehicles.first { vehicle in
            let state = store.state(for: vehicle)
            return state.buyNowAvailable && state.leader != .buyer
        }
    }

    @Test func aPlacedBidClosesTheSheetAndLeavesABanner() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world)
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        let minimum = store.state(for: lot).minimumNextBid

        let close = await flow.submit(.bid(amount: minimum), vehicleID: lot.id, store: store)

        #expect(close)
        #expect(flow.failure == nil)
        #expect(flow.banner?.kind == .success)
        #expect(flow.banner?.message.hasPrefix("Bid placed. You're winning at") == true)
        #expect(store.state(for: lot).leader == .buyer)
        #expect(!flow.isSubmitting)
    }

    @Test func aNetworkFailureStaysOnTheSheetWithTryAgainAndPlacesNothing() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, error: .serverUnavailable)
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        let minimum = store.state(for: lot).minimumNextBid
        let before = store.ledger

        let close = await flow.submit(.bid(amount: minimum), vehicleID: lot.id, store: store)

        #expect(!close)
        #expect(flow.failure?.canRetry == true)
        #expect(flow.failure?.message == "Couldn't reach the auction. Your bid wasn't placed.")
        #expect(flow.banner == nil)
        #expect(store.ledger == before)
    }

    @Test func tryAgainSendsTheSameAmountAndClearsTheFailure() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, error: .timedOut)
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        let amount = store.state(for: lot).minimumNextBid
        _ = await flow.submit(.bid(amount: amount), vehicleID: lot.id, store: store)
        let first = try #require(flow.failure)

        _ = await flow.submit(.bid(amount: amount), vehicleID: lot.id, store: store)

        #expect(flow.failure?.canRetry == true)
        #expect(flow.failure?.id != first.id)
    }

    @Test func tryAgainSendsTheNewAmountInOneTapWhenTheLotMoved() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, error: .serverUnavailable)
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        let minimum = store.state(for: lot).minimumNextBid
        _ = await flow.submit(.bid(amount: minimum), vehicleID: lot.id, store: store)
        #expect(flow.failure?.canRetry == true)

        // The amount on the button changed since the failure: one tap sends it, no extra question.
        let close = await flow.submit(.bid(amount: minimum + 100), vehicleID: lot.id, store: store)

        #expect(!close)
        #expect(flow.failure?.request == .bid(amount: minimum + 100))
        #expect(flow.failure?.canRetry == true)
    }

    @Test func theSpinnerStaysUpForTheMinimumTime() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world)
        let held = Recorded<Duration>()
        let flow = BidFlow(minimumSendingTime: .seconds(60), successHoldTime: .zero) { held.values.append($0) }
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())

        _ = await flow.submit(.bid(amount: store.state(for: lot).minimumNextBid), vehicleID: lot.id, store: store)

        // The instant network answered at once, so the flow held for the rest of the minute.
        #expect(held.values.count == 1)
        #expect(held.values.allSatisfy { $0 > .seconds(50) && $0 <= .seconds(60) })
    }

    @Test func theButtonShowsTheWinBeforeTheSheetCloses() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world)
        let lot = try #require(store.liveLot())
        let amount = store.state(for: lot).minimumNextBid
        let shown = Recorded<String?>()
        var flow: BidFlow!
        flow = BidFlow(minimumSendingTime: .zero, successHoldTime: .milliseconds(900)) { _ in
            shown.values.append(flow.confirmation)
            // The detail screen waits: no banner while the button shows the result.
            #expect(flow.banner == nil)
        }
        flow.sheetAppeared()

        let close = await flow.submit(.bid(amount: amount), vehicleID: lot.id, store: store)

        #expect(close)
        #expect(shown.values == [BidCopy.confirmedTitle(for: .bid(amount: amount), banner: try #require(flow.banner))])
        #expect(shown.values.first??.hasPrefix("You're winning at") == true)
        // The sheet played the success haptic, so the detail screen doesn't play it again.
        #expect(flow.banner?.shownInSheet == true)
        flow.sheetDisappeared()
        #expect(flow.confirmation == nil)
    }

    @Test func noHoldWhenNobodyIsLookingAtTheSheet() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world)
        let lot = try #require(store.liveLot())
        let held = Recorded<Duration>()
        let flow = BidFlow(minimumSendingTime: .zero, successHoldTime: .seconds(5)) { held.values.append($0) }

        let close = await flow.submit(.bid(amount: store.state(for: lot).minimumNextBid), vehicleID: lot.id, store: store)

        #expect(close)
        #expect(held.values.isEmpty)
        #expect(flow.banner?.shownInSheet == false)
    }

    @Test func aLotThatEndsDuringTheHoldDoesNotShowWinning() async throws {
        let world = StoreWorld()
        let clock = world.clock
        let store = await loadedStore(world)
        let lot = try #require(store.liveLot())
        let endsAt = try #require(store.windows[lot.id]).endsAt
        let amount = store.state(for: lot).minimumNextBid
        let leadingWhenHeld = Recorded<Bool>()
        // The hold runs once the bid has landed. The auction ends while the spinner is still up.
        let flow = BidFlow(minimumSendingTime: .seconds(60)) { _ in
            leadingWhenHeld.values.append(store.state(for: lot).leader == .buyer)
            clock.set(endsAt.addingTimeInterval(1))
            store.tick()
        }
        flow.sheetAppeared()

        let close = await flow.submit(.bid(amount: amount), vehicleID: lot.id, store: store)

        #expect(leadingWhenHeld.values == [true])
        #expect(close)
        #expect(flow.banner == nil)
    }

    @Test func beingBeatenToItMovesBackToTheNewMinimum() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, error: .bidRejected(.belowMinimum(minimum: 99_900)))
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        flow.select(store.state(for: lot).minimumNextBid + 500)

        let close = await flow.submit(.bid(amount: store.state(for: lot).minimumNextBid + 500), vehicleID: lot.id, store: store)

        #expect(!close)
        #expect(flow.selectedAmount == nil)
        #expect(flow.failure?.canRetry == false)
        #expect(flow.failure?.message.contains("99,900") == true)
    }

    @Test func aBidThatArrivesAfterTheEndClosesWithAMessage() async throws {
        let world = StoreWorld()
        let clock = world.clock
        let store = world.makeStore { SlowService(dependencies: $0, clock: clock, delay: 2) }
        await store.load()
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        let endsAt = try #require(store.windows[lot.id]).endsAt
        clock.set(endsAt.addingTimeInterval(-1))
        store.tick()
        let amount = store.state(for: lot).minimumNextBid

        let close = await flow.submit(.bid(amount: amount), vehicleID: lot.id, store: store)

        #expect(close)
        #expect(flow.banner?.kind == .problem)
        #expect(flow.banner?.message == "The auction ended before your bid arrived. Your bid wasn't placed.")
        #expect(flow.failure == nil)
    }

    @Test func aFailureWithNoSheetOpenBecomesABanner() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, error: .serverUnavailable)
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        flow.sheetDisappeared()
        let lot = try #require(store.liveLot())

        let close = await flow.submit(.bid(amount: store.state(for: lot).minimumNextBid), vehicleID: lot.id, store: store)

        #expect(close)
        #expect(flow.banner?.kind == .problem)
        #expect(flow.failure == nil)
    }

    @Test func buyNowEndsTheAuctionAndLeavesABanner() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world)
        let lot = try #require(buyNowLot(store))
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()

        let close = await flow.submit(.buyNow, vehicleID: lot.id, store: store)

        #expect(close)
        #expect(flow.banner?.message.hasPrefix("You bought it for") == true)
        #expect(store.state(for: lot).outcome == .wonByBuyNow)
    }

    @Test func aBuyNowFailureCanBeRetried() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, error: .offline)
        let lot = try #require(buyNowLot(store))
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()

        let close = await flow.submit(.buyNow, vehicleID: lot.id, store: store)

        #expect(!close)
        #expect(flow.failure?.request == .buyNow)
        #expect(flow.failure?.canRetry == true)
        #expect(flow.failure?.message == "You're offline. Your purchase wasn't placed.")
    }

    @Test func theWinningBannerClearsWhenTheRivalOutbids() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, rival: true)
        let lot = try #require(store.liveLot(rivalAnswers: true))
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let minimum = store.state(for: lot).minimumNextBid
        _ = await flow.submit(.bid(amount: minimum), vehicleID: lot.id, store: store)
        #expect(flow.banner != nil)
        flow.reconcile(with: store.state(for: lot))
        #expect(flow.banner != nil)

        world.clock.advance(by: 11)
        store.tick()
        flow.reconcile(with: store.state(for: lot))

        #expect(store.state(for: lot).leader == .otherDealer)
        #expect(flow.banner == nil)
    }

    @Test func aProblemBannerStaysWhenTheLotMoves() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world)
        let lot = try #require(store.liveLot())
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        flow.sheetDisappeared()
        let failing = await loadedStore(StoreWorld(), error: .unknownVehicle)
        let failingLot = try #require(failing.liveLot())
        _ = await flow.submit(.bid(amount: 1), vehicleID: failingLot.id, store: failing)
        #expect(flow.banner?.kind == .problem)
        flow.reconcile(with: store.state(for: lot))
        #expect(flow.banner != nil)
    }

    @Test func pickingAnAmountClearsTheFailure() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, error: .timedOut)
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        _ = await flow.submit(.bid(amount: store.state(for: lot).minimumNextBid), vehicleID: lot.id, store: store)
        #expect(flow.failure != nil)
        flow.select(50_000)
        #expect(flow.failure == nil)
        #expect(flow.selectedAmount == 50_000)
    }

    @Test func reopeningTheSheetStartsFresh() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, error: .timedOut)
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        _ = await flow.submit(.bid(amount: store.state(for: lot).minimumNextBid), vehicleID: lot.id, store: store)
        flow.select(60_000)
        flow.sheetDisappeared()
        flow.sheetAppeared()
        #expect(flow.selectedAmount == nil)
        #expect(flow.failure == nil)
    }

    @Test func theLotStaysHeldUntilTheSheetIsGone() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world)
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        let before = store.state(for: lot)

        let close = await flow.submit(.bid(amount: before.minimumNextBid), vehicleID: lot.id, store: store)

        #expect(close)
        // The sheet keeps drawing the lot as it was when sent, not the one where the buyer now leads.
        #expect(flow.heldState == before)
        #expect(store.state(for: lot).leader == .buyer)
        // The sheet stays busy while it closes, but the detail bar under it isn't sending any more.
        #expect(flow.sheetIsBusy(vehicleID: lot.id, store: store))
        #expect(!flow.isSending(vehicleID: lot.id, store: store))
        flow.sheetDisappeared()
        #expect(flow.heldState == nil)
        #expect(!flow.sheetIsBusy(vehicleID: lot.id, store: store))
    }

    @Test func aFailureLetsGoOfTheHeldLotSoTheSheetShowsTheTruth() async throws {
        let world = StoreWorld()
        let store = await loadedStore(world, error: .timedOut)
        let flow = BidFlow(minimumSendingTime: .zero)
        flow.sheetAppeared()
        let lot = try #require(store.liveLot())
        let close = await flow.submit(.bid(amount: store.state(for: lot).minimumNextBid), vehicleID: lot.id, store: store)
        #expect(!close)
        #expect(flow.heldState == nil)
    }
}
