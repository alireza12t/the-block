import Foundation
@testable import AuctionKit

/// Stands in for the store: holds one ledger and judges requests with `AuctionDesk`.
actor InMemoryLedger: LedgerAccess {
    private let vehicles: [String: Vehicle]
    private let window: AuctionWindow
    private let rival: any RivalBidding
    private(set) var ledger: BuyerLedger

    init(vehicles: [Vehicle], window: AuctionWindow = Fixture.window, rival: any RivalBidding = NoRival(), ledger: BuyerLedger? = nil) {
        self.vehicles = Dictionary(uniqueKeysWithValues: vehicles.map { ($0.id, $0) })
        self.window = window
        self.rival = rival
        self.ledger = ledger ?? BuyerLedger(anchor: Fixture.start)
    }

    func receive(_ request: BidRequest, vehicleID: String, at now: Date) -> Result<BidReceipt, AuctionServiceError> {
        guard let vehicle = vehicles[vehicleID] else { return .failure(.unknownVehicle) }
        return AuctionDesk.receive(request, vehicle: vehicle, window: window, ledger: &ledger, rival: rival, now: now)
    }
}

/// A test world: one lot, a ledger, a manual clock, and a service wired to them.
struct ServiceWorld {
    let vehicle: Vehicle
    let clock: ManualClock
    let ledger: InMemoryLedger
    let service: SimulatedAuctionService

    init(
        profile: NetworkProfile = .realistic,
        online: Bool = true,
        seed: UInt64 = 1,
        now: Date = Fixture.live,
        rival: any RivalBidding = NoRival(),
        startingLedger: BuyerLedger? = nil,
        sparesFirstLoad: Bool = false
    ) {
        let vehicle = Fixture.vehicle()
        let clock = ManualClock(now: now)
        let ledger = InMemoryLedger(vehicles: [vehicle], rival: rival, ledger: startingLedger)
        self.vehicle = vehicle
        self.clock = clock
        self.ledger = ledger
        service = SimulatedAuctionService(
            inventory: { [vehicle] in [vehicle] },
            ledger: ledger,
            clock: clock,
            profile: { profile },
            isOnline: { online },
            random: SeededRandomNumberGenerator(seed: seed),
            sparesFirstLoad: sparesFirstLoad
        )
    }
}
