import Foundation
@testable import AuctionKit

/// Hand-built lots for edge cases. `Vehicle` only decodes from JSON, so fixtures go through the loader.
enum Fixture {
    static let start = Date(timeIntervalSince1970: 1_800_000_000)
    static let window = AuctionWindow(startsAt: start, endsAt: start.addingTimeInterval(24 * 60 * 60))
    static var live: Date { start.addingTimeInterval(60 * 60) }
    static var beforeStart: Date { start.addingTimeInterval(-60) }
    static var afterEnd: Date { window.endsAt.addingTimeInterval(1) }

    static func vehicle(
        id: String = "lot-1",
        trim: String = "Base",
        startingBid: Int = 10_000,
        currentBid: Int? = nil,
        bidCount: Int? = nil,
        reserve: Int? = nil,
        buyNow: Int? = nil
    ) -> Vehicle {
        let json: [String: Any] = [
            "id": id, "vin": "TESTVIN0000000001", "year": 2020, "make": "Test", "model": "Car", "trim": trim,
            "body_style": "Sedan", "exterior_color": "Blue", "interior_color": "Black", "engine": "2.0L I4",
            "transmission": "automatic", "drivetrain": "FWD", "odometer_km": 50_000, "fuel_type": "gasoline",
            "condition_grade": 3.5, "condition_report": "Fine.", "damage_notes": [], "title_status": "clean",
            "province": "Ontario", "city": "Toronto", "auction_start": "2026-04-03T12:00:00",
            "starting_bid": startingBid,
            "reserve_price": reserve as Any? ?? NSNull(),
            "buy_now_price": buyNow as Any? ?? NSNull(),
            "images": ["https://placehold.co/800x600"],
            "selling_dealership": "Test Motors", "lot": "T-0001",
            "current_bid": currentBid as Any? ?? NSNull(),
            "bid_count": bidCount ?? (currentBid == nil ? 0 : 1),
        ]
        let data = try! JSONSerialization.data(withJSONObject: [json])
        return try! VehicleLoader.decode(data)[0]
    }

    static func realVehicle(lot: String) throws -> Vehicle {
        let vehicles = try VehicleLoader.loadBundled()
        guard let vehicle = vehicles.first(where: { $0.lot == lot }) else { throw CocoaError(.fileNoSuchFile) }
        return vehicle
    }

    static func bid(_ vehicle: Vehicle, _ amount: Int, at date: Date) -> BuyerAction {
        .bid(vehicleID: vehicle.id, amount: amount, at: date)
    }

    static func buyNow(_ vehicle: Vehicle, at date: Date) -> BuyerAction {
        .buyNow(vehicleID: vehicle.id, at: date)
    }

    static func state(
        _ vehicle: Vehicle,
        _ actions: [BuyerAction] = [],
        rival: any RivalBidding = NoRival(),
        now: Date = live
    ) -> LotState {
        LotState.derive(vehicle: vehicle, window: window, actions: actions, rival: rival, now: now)
    }
}

/// Always answers a buyer bid with one $100 step after `delay` seconds.
struct StepRival: RivalBidding {
    var delay: TimeInterval = 5
    var step = BidRules.increment

    func reply(toBuyerBid amount: Int, placedAt: Date, vehicle: Vehicle, window: AuctionWindow) -> RivalBid? {
        RivalBid(amount: amount + step, at: placedAt.addingTimeInterval(delay))
    }
}
