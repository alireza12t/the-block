import Foundation
import Synchronization
import Testing
@testable import AuctionKit

struct SimulatedAuctionServiceTests {
    // MARK: Delays

    @Test func inventoryDelaysStayInsideTheRealisticRange() async throws {
        let world = ServiceWorld(profile: .realistic)
        var attempts = 0
        while attempts < 300 {
            attempts += 1
            _ = try? await world.service.loadInventory()
        }
        let sleeps = world.clock.sleeps
        #expect(sleeps.count == 300)
        #expect(sleeps.allSatisfy { (0.6...2.0).contains($0) })
        #expect(Set(sleeps).count > 250, "delays should vary, not repeat")
        #expect(sleeps.min()! < 0.8 && sleeps.max()! > 1.8, "delays should spread over the range")
    }

    @Test func bidDelaysStayInsideTheRealisticRange() async throws {
        let world = ServiceWorld(profile: .realistic)
        for _ in 0..<300 {
            // Below the minimum, so it always arrives and is rejected without changing anything.
            _ = try? await world.service.placeBid(vehicleID: world.vehicle.id, amount: 100)
        }
        let sleeps = world.clock.sleeps
        #expect(sleeps.count == 300)
        #expect(sleeps.allSatisfy { (0.4...1.5).contains($0) })
        #expect(Set(sleeps).count > 250)
    }

    @Test func fastDelaysAreShort() async throws {
        let world = ServiceWorld(profile: .fast)
        for _ in 0..<100 {
            _ = try await world.service.loadInventory()
            _ = try? await world.service.placeBid(vehicleID: world.vehicle.id, amount: 100)
        }
        #expect(world.clock.sleeps.count == 200)
        #expect(world.clock.sleeps.allSatisfy { (0.05...0.2).contains($0) })
    }

    @Test func instantNeverWaits() async throws {
        let world = ServiceWorld(profile: .instant)
        _ = try await world.service.loadInventory()
        _ = try await world.service.placeBid(vehicleID: world.vehicle.id, amount: 10_000)
        #expect(world.clock.sleeps.isEmpty)
    }

    // MARK: Failure rates

    private func failureRate(_ profile: NetworkProfile, seed: UInt64 = 7, runs: Int = 6_000, bids: Bool) async -> Double {
        let world = ServiceWorld(profile: profile, seed: seed)
        var failures = 0
        for _ in 0..<runs {
            do {
                if bids {
                    // Rejected by the rules when it arrives, which is not a network failure.
                    _ = try await world.service.placeBid(vehicleID: world.vehicle.id, amount: 100)
                } else {
                    _ = try await world.service.loadInventory()
                }
            } catch let error as AuctionServiceError {
                if error.isNetworkFailure { failures += 1 }
            } catch {
                Issue.record("unexpected error \(error)")
            }
        }
        return Double(failures) / Double(runs)
    }

    @Test func realisticFailsAboutOneInTenForInventory() async {
        let rate = await failureRate(.realistic, bids: false)
        #expect(abs(rate - 1.0 / 10) < 0.02, "got \(rate)")
    }

    @Test func realisticFailsAboutOneInTwelveForBids() async {
        let rate = await failureRate(.realistic, bids: true)
        #expect(abs(rate - 1.0 / 12) < 0.02, "got \(rate)")
    }

    @Test func unreliableFailsAboutOneInThree() async {
        let inventory = await failureRate(.unreliable, bids: false)
        let bids = await failureRate(.unreliable, bids: true)
        #expect(abs(inventory - 1.0 / 3) < 0.03, "got \(inventory)")
        #expect(abs(bids - 1.0 / 3) < 0.03, "got \(bids)")
    }

    @Test func fastAndInstantNeverFail() async {
        #expect(await failureRate(.fast, runs: 2_000, bids: false) == 0)
        #expect(await failureRate(.fast, runs: 2_000, bids: true) == 0)
        #expect(await failureRate(.instant, runs: 2_000, bids: false) == 0)
        #expect(await failureRate(.instant, runs: 2_000, bids: true) == 0)
    }

    @Test func bothKindsOfFailureHappen() async {
        let world = ServiceWorld(profile: .unreliable)
        var seen: Set<AuctionServiceError> = []
        for _ in 0..<200 {
            do { _ = try await world.service.loadInventory() } catch let error as AuctionServiceError { seen.insert(error) } catch {}
        }
        #expect(seen == [.timedOut, .serverUnavailable])
    }

    @Test func sameSeedGivesTheSameRun() async {
        func run() async -> [Bool] {
            let world = ServiceWorld(profile: .unreliable, seed: 99)
            var results: [Bool] = []
            for _ in 0..<50 { results.append((try? await world.service.loadInventory()) != nil) }
            return results
        }
        #expect(await run() == run())
    }

    // MARK: Offline

    @Test(arguments: NetworkProfile.allCases)
    func offlineFailsAtOnceWithoutSleeping(profile: NetworkProfile) async {
        let world = ServiceWorld(profile: profile, online: false)
        await #expect(throws: AuctionServiceError.offline) { try await world.service.loadInventory() }
        await #expect(throws: AuctionServiceError.offline) {
            try await world.service.placeBid(vehicleID: world.vehicle.id, amount: 10_000)
        }
        await #expect(throws: AuctionServiceError.offline) { try await world.service.buyNow(vehicleID: world.vehicle.id) }
        #expect(world.clock.sleeps.isEmpty)
        #expect(await world.ledger.ledger.actions.isEmpty)
    }

    @Test func losingTheConnectionDuringTheWaitFailsOffline() async {
        // Online for the first look, offline for the second.
        let calls = CallCounter()
        let clock = ManualClock(now: Fixture.live)
        let ledger = InMemoryLedger(vehicles: [Fixture.vehicle()])
        let service = SimulatedAuctionService(
            inventory: { [] },
            ledger: ledger,
            clock: clock,
            profile: { .realistic },
            isOnline: { await calls.next() == 1 },
            random: SeededRandomNumberGenerator(seed: 3)
        )
        await #expect(throws: AuctionServiceError.offline) {
            try await service.placeBid(vehicleID: "lot-1", amount: 10_000)
        }
        #expect(clock.sleeps.count == 1)
        #expect(await ledger.ledger.actions.isEmpty)
    }

    // MARK: A forced failure

    /// Says yes once when armed, then clears itself, the way the app's test switch does.
    private final class OneShot: Sendable {
        private let armed: Mutex<Bool>
        init(armed: Bool) { self.armed = Mutex(armed) }
        func arm() { armed.withLock { $0 = true } }
        var isArmed: Bool { armed.withLock { $0 } }
        func take() -> Bool { armed.withLock { state in defer { state = false }; return state } }
    }

    private func serviceWithOneShot(_ shot: OneShot, ledger: InMemoryLedger, clock: ManualClock) -> SimulatedAuctionService {
        SimulatedAuctionService(
            inventory: { [Fixture.vehicle()] },
            ledger: ledger,
            clock: clock,
            profile: { .realistic },
            takeForcedFailure: { shot.take() },
            random: SeededRandomNumberGenerator(seed: 5)
        )
    }

    @Test func aForcedFailureFailsTheNextBidAfterItsWaitAndSavesNothing() async throws {
        let vehicle = Fixture.vehicle()
        let clock = ManualClock(now: Fixture.live)
        let ledger = InMemoryLedger(vehicles: [vehicle])
        let shot = OneShot(armed: true)
        let service = serviceWithOneShot(shot, ledger: ledger, clock: clock)

        // Loading the inventory in between does not use it up.
        _ = try await service.loadInventory()
        #expect(shot.isArmed)

        let error = await #expect(throws: AuctionServiceError.self) {
            try await service.placeBid(vehicleID: vehicle.id, amount: 10_000)
        }
        #expect(error?.isNetworkFailure == true)
        #expect(clock.sleeps.count == 2, "the load waited, and so did the bid")
        #expect(await ledger.ledger.actions.isEmpty)
        #expect(!shot.isArmed)

        // The one after it goes through.
        let receipt = try await service.placeBid(vehicleID: vehicle.id, amount: 10_000)
        #expect(receipt.lot.currentBid == 10_000)
    }

    @Test func aForcedFailureAlsoHitsBuyNow() async throws {
        let vehicle = Fixture.vehicle(buyNow: 20_000)
        let clock = ManualClock(now: Fixture.live)
        let ledger = InMemoryLedger(vehicles: [vehicle])
        let shot = OneShot(armed: true)
        let service = serviceWithOneShot(shot, ledger: ledger, clock: clock)

        await #expect(throws: AuctionServiceError.serverUnavailable) { try await service.buyNow(vehicleID: vehicle.id) }
        #expect(await ledger.ledger.actions.isEmpty)
        _ = try await service.buyNow(vehicleID: vehicle.id)
        #expect(await ledger.ledger.actions.count == 1)
    }

    @Test func aForcedFailureAddsNoRandomDraws() async throws {
        // The same seed gives the same delays whether or not a failure was forced.
        func delays(forcing: Bool) async -> [TimeInterval] {
            let vehicle = Fixture.vehicle()
            let clock = ManualClock(now: Fixture.live)
            let service = serviceWithOneShot(OneShot(armed: forcing), ledger: InMemoryLedger(vehicles: [vehicle]), clock: clock)
            _ = try? await service.placeBid(vehicleID: vehicle.id, amount: 10_000)
            _ = try? await service.placeBid(vehicleID: vehicle.id, amount: 10_100)
            return clock.sleeps
        }
        #expect(await delays(forcing: true) == delays(forcing: false))
    }

    // MARK: The ledger

    @Test func acceptedBidIsSavedAtTheMomentItArrived() async throws {
        let world = ServiceWorld(profile: .realistic)
        let sentAt = world.clock.now
        let receipt = try await world.service.placeBid(vehicleID: world.vehicle.id, amount: 10_000)
        let delay = try #require(world.clock.sleeps.first)
        #expect(receipt.acceptedAt == sentAt.addingTimeInterval(delay))
        #expect(receipt.acceptedAt == world.clock.now)
        #expect(receipt.action == .bid(vehicleID: world.vehicle.id, amount: 10_000, at: world.clock.now))
        #expect(receipt.lot.currentBid == 10_000)
        #expect(receipt.lot.leader == .buyer)
        #expect(await world.ledger.ledger.actions == [receipt.action])
    }

    @Test func buyNowIsSavedToo() async throws {
        let vehicle = Fixture.vehicle(buyNow: 20_000)
        let clock = ManualClock(now: Fixture.live)
        let ledger = InMemoryLedger(vehicles: [vehicle])
        let service = SimulatedAuctionService(inventory: { [] }, ledger: ledger, clock: clock, profile: { .instant })
        let receipt = try await service.buyNow(vehicleID: vehicle.id)
        #expect(receipt.lot.isBought)
        #expect(await ledger.ledger.actions == [.buyNow(vehicleID: vehicle.id, at: Fixture.live)])
    }

    @Test func aFailedRequestLeavesTheLedgerAlone() async throws {
        var failed = 0
        var succeeded = 0
        for seed in 0..<80 {
            let world = ServiceWorld(profile: .unreliable, seed: UInt64(seed))
            do {
                let receipt = try await world.service.placeBid(vehicleID: world.vehicle.id, amount: 10_000)
                succeeded += 1
                #expect(await world.ledger.ledger.actions == [receipt.action])
            } catch let error as AuctionServiceError {
                #expect(error.isNetworkFailure)
                failed += 1
                #expect(await world.ledger.ledger.actions.isEmpty)
            }
        }
        #expect(failed > 10)
        #expect(succeeded > 10)
    }

    @Test func unknownVehicleIsReported() async {
        let world = ServiceWorld(profile: .instant)
        await #expect(throws: AuctionServiceError.unknownVehicle) {
            try await world.service.placeBid(vehicleID: "nope", amount: 10_000)
        }
    }

    // MARK: Rules at arrival

    @Test func auctionEndingDuringTheWaitGivesEnded() async {
        // 0.1 s left, and every wait is at least 0.4 s.
        let world = ServiceWorld(profile: .realistic, now: Fixture.window.endsAt.addingTimeInterval(-0.1))
        await #expect(throws: AuctionServiceError.bidRejected(.ended)) {
            try await world.service.placeBid(vehicleID: world.vehicle.id, amount: 10_000)
        }
        #expect(await world.ledger.ledger.actions.isEmpty)
    }

    @Test func buyNowAfterTheAuctionEndedGivesEnded() async {
        let vehicle = Fixture.vehicle(buyNow: 20_000)
        let clock = ManualClock(now: Fixture.window.endsAt.addingTimeInterval(-0.1))
        let ledger = InMemoryLedger(vehicles: [vehicle])
        let service = SimulatedAuctionService(
            inventory: { [] }, ledger: ledger, clock: clock, profile: { .realistic },
            random: SeededRandomNumberGenerator(seed: 1)
        )
        await #expect(throws: AuctionServiceError.buyNowRejected(.ended)) {
            try await service.buyNow(vehicleID: vehicle.id)
        }
        #expect(await ledger.ledger.actions.isEmpty)
    }

    @Test func rivalReplyDuringTheWaitGivesBelowMinimum() async {
        // The buyer bid 10,000 an hour in. The rival answers 5 seconds later with 10,100.
        let bidAt = Fixture.live
        let ledger = BuyerLedger(anchor: Fixture.start, actions: [.bid(vehicleID: "lot-1", amount: 10_000, at: bidAt)])
        // The buyer sends 10,100 at 4.9 s, before the reply. It arrives after at least 0.4 s more.
        let world = ServiceWorld(
            profile: .realistic,
            now: bidAt.addingTimeInterval(4.9),
            rival: StepRival(delay: 5),
            startingLedger: ledger
        )
        await #expect(throws: AuctionServiceError.bidRejected(.belowMinimum(minimum: 10_200))) {
            try await world.service.placeBid(vehicleID: world.vehicle.id, amount: 10_100)
        }
        #expect(await world.ledger.ledger == ledger)
    }

    @Test func rejectionMessagesAreInPlainWords() {
        let ended = AuctionServiceError.bidRejected(.ended).message(for: .bid(amount: 10_000))
        #expect(ended == "The auction ended before your bid arrived.")
        let minimum = AuctionServiceError.bidRejected(.belowMinimum(minimum: 10_200)).message(for: .bid(amount: 10_100))
        #expect(minimum.hasPrefix("Another bidder got there first. The new minimum is "))
        #expect(minimum.contains("10,200"))
        #expect(AuctionServiceError.timedOut.message(for: .bid(amount: 1)) == "Couldn't reach the auction. Your bid wasn't placed.")
        #expect(AuctionServiceError.offline.message(for: .buyNow) == "You're offline. Your purchase wasn't placed.")
    }

    @Test func buyNowMessagesNeverTalkAboutBids() {
        let errors: [AuctionServiceError] = [
            .offline, .timedOut, .serverUnavailable, .unknownVehicle, .requestInProgress, .auctionsRestarted, .couldNotSave,
            .buyNowRejected(.notOpenYet), .buyNowRejected(.ended), .buyNowRejected(.alreadyBought),
            .buyNowRejected(.noBuyNowPrice), .buyNowRejected(.bidReachedBuyNow),
        ]
        for error in errors {
            #expect(!error.message(for: .buyNow).lowercased().contains("bid"), "\(error)")
        }
        #expect(!AuctionServiceError.timedOut.errorDescription!.lowercased().contains("bid"))
    }
}

private actor CallCounter {
    private var calls = 0
    func next() -> Int {
        calls += 1
        return calls
    }

    // MARK: First load

    /// QA Q3-01: the demo's first screen is the list, whatever the profile. Only the first load is spared.
    @Test func aSparedFirstLoadNeverFailsAtRandom() async throws {
        var laterFailures = 0
        for seed in UInt64(0)..<300 {
            let world = ServiceWorld(profile: .unreliable, seed: seed, sparesFirstLoad: true)
            _ = try await world.service.loadInventory()
            for _ in 0..<3 {
                do { _ = try await world.service.loadInventory() } catch { laterFailures += 1 }
            }
        }
        #expect(laterFailures > 150, "later loads still fail about one in three (got \(laterFailures) of 900)")
    }

    @Test func aSparedFirstLoadStillFailsOffline() async {
        let world = ServiceWorld(profile: .unreliable, online: false, sparesFirstLoad: true)
        await #expect(throws: AuctionServiceError.offline) { try await world.service.loadInventory() }
    }
}
