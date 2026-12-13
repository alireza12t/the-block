import Foundation
import os

public struct Vehicle: Decodable, Sendable, Identifiable, Hashable {
    public let id: String
    public let vin: String
    public let year: Int
    public let make: String
    public let model: String
    public let trim: String
    public let bodyStyle: String
    public let exteriorColor: String
    public let interiorColor: String
    public let engine: String
    public let transmission: String
    public let drivetrain: String
    public let odometerKm: Int
    public let fuelType: String
    /// 1.0 to 5.0. The data mixes whole numbers and decimals.
    public let conditionGrade: Double
    public let conditionReport: String
    /// Empty for 68 of the 200 cars.
    public let damageNotes: [String]
    public let titleStatus: String
    public let province: String
    public let city: String
    /// Zoneless local time, exactly as in the data. Time normalization lives in AuctionSchedule.
    public let auctionStart: String
    public let startingBid: Int
    public let reservePrice: Int?
    public let buyNowPrice: Int?
    public let imageURLs: [URL]
    public let sellingDealership: String
    public let lot: String
    public let currentBid: Int?
    public let bidCount: Int

    enum CodingKeys: String, CodingKey {
        case id, vin, year, make, model, trim, engine, transmission, drivetrain, province, city, lot
        case bodyStyle = "body_style"
        case exteriorColor = "exterior_color"
        case interiorColor = "interior_color"
        case odometerKm = "odometer_km"
        case fuelType = "fuel_type"
        case conditionGrade = "condition_grade"
        case conditionReport = "condition_report"
        case damageNotes = "damage_notes"
        case titleStatus = "title_status"
        case auctionStart = "auction_start"
        case startingBid = "starting_bid"
        case reservePrice = "reserve_price"
        case buyNowPrice = "buy_now_price"
        case imageURLs = "images"
        case sellingDealership = "selling_dealership"
        case currentBid = "current_bid"
        case bidCount = "bid_count"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        vin = try c.decode(String.self, forKey: .vin)
        year = try c.decode(Int.self, forKey: .year)
        make = try c.decode(String.self, forKey: .make)
        model = try c.decode(String.self, forKey: .model)
        trim = try c.decode(String.self, forKey: .trim)
        bodyStyle = try c.decode(String.self, forKey: .bodyStyle)
        exteriorColor = try c.decode(String.self, forKey: .exteriorColor)
        interiorColor = try c.decode(String.self, forKey: .interiorColor)
        engine = try c.decode(String.self, forKey: .engine)
        transmission = try c.decode(String.self, forKey: .transmission)
        drivetrain = try c.decode(String.self, forKey: .drivetrain)
        odometerKm = try c.decode(Int.self, forKey: .odometerKm)
        fuelType = try c.decode(String.self, forKey: .fuelType)
        conditionGrade = try c.decode(Double.self, forKey: .conditionGrade)
        conditionReport = try c.decode(String.self, forKey: .conditionReport)
        damageNotes = try c.decode([String].self, forKey: .damageNotes)
        titleStatus = try c.decode(String.self, forKey: .titleStatus)
        province = try c.decode(String.self, forKey: .province)
        city = try c.decode(String.self, forKey: .city)
        auctionStart = try c.decode(String.self, forKey: .auctionStart)
        startingBid = try c.decode(Int.self, forKey: .startingBid)
        reservePrice = try c.decodeIfPresent(Int.self, forKey: .reservePrice)
        buyNowPrice = try c.decodeIfPresent(Int.self, forKey: .buyNowPrice)
        let rawImages = try c.decode([String].self, forKey: .imageURLs)
        // A photo that isn't a URL is dropped. The car and its other photos still load.
        let vehicleID = id
        imageURLs = rawImages.compactMap { raw in
            let url = Vehicle.pngURL(from: raw)
            if url == nil { Vehicle.log.warning("Dropped a bad photo URL on vehicle \(vehicleID, privacy: .public): \(raw, privacy: .public)") }
            return url
        }
        sellingDealership = try c.decode(String.self, forKey: .sellingDealership)
        lot = try c.decode(String.self, forKey: .lot)
        currentBid = try c.decodeIfPresent(Int.self, forKey: .currentBid)
        bidCount = try c.decode(Int.self, forKey: .bidCount)
    }

    private static let log = Logger(subsystem: "com.alireza12t.theblock", category: "Vehicle")

    public var gradeBand: GradeBand { GradeBand(grade: conditionGrade) }

    /// placehold.co serves SVG by default, which iOS can't draw. Adding `.png` to the path fixes it.
    static func pngURL(from string: String) -> URL? {
        guard var parts = URLComponents(string: string) else { return nil }
        if parts.host?.lowercased() == "placehold.co" {
            var path = parts.path
            while path.hasSuffix("/") { path.removeLast() }
            let last = (path as NSString).lastPathComponent
            if let dot = last.lastIndex(of: "."), dot != last.startIndex {
                path = String(path.dropLast(last.count - last.distance(from: last.startIndex, to: dot)))
            }
            parts.path = path + ".png"
        }
        return parts.url
    }
}

public enum GradeBand: String, Sendable, CaseIterable {
    case good = "Good"
    case average = "Average"
    case belowAverage = "Below average"
    case heavyDamage = "Heavy damage"

    public init(grade: Double) {
        switch grade {
        case 4.0...: self = .good
        case 3.0..<4.0: self = .average
        case 2.0..<3.0: self = .belowAverage
        default: self = .heavyDamage
        }
    }
}
