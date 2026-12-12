import Foundation
import Testing
@testable import AuctionKit

struct VehicleTests {
    let vehicles: [Vehicle]

    init() throws {
        vehicles = try VehicleLoader.loadBundled()
    }

    @Test func decodesAll200() {
        #expect(vehicles.count == 200)
        #expect(Set(vehicles.map(\.id)).count == 200)
    }

    @Test func nullableCounts() {
        #expect(vehicles.filter { $0.buyNowPrice == nil }.count == 161)
        #expect(vehicles.filter { $0.reservePrice == nil }.count == 60)
        #expect(vehicles.filter { $0.currentBid == nil }.count == 112)
        #expect(vehicles.filter { $0.damageNotes.isEmpty }.count == 68)
    }

    @Test func titleCounts() {
        #expect(vehicles.filter { $0.titleStatus == "rebuilt" }.count == 16)
        #expect(vehicles.filter { $0.titleStatus == "salvage" }.count == 14)
    }

    @Test func imagesAskForPNG() {
        for vehicle in vehicles {
            #expect(!vehicle.imageURLs.isEmpty)
            for url in vehicle.imageURLs {
                #expect(url.absoluteString.contains("placehold.co/"))
                #expect(url.path.hasSuffix(".png"))
            }
        }
    }

    @Test func pngRewriteKeepsQuery() {
        let url = Vehicle.pngURL(from: "https://placehold.co/800x600/1a1a2e/eaeaea?text=A+B")
        #expect(url?.absoluteString == "https://placehold.co/800x600/1a1a2e/eaeaea.png?text=A+B")
    }

    @Test func gradeBandEdges() {
        #expect(GradeBand(grade: 5.0) == .good)
        #expect(GradeBand(grade: 4.0) == .good)
        #expect(GradeBand(grade: 3.9) == .average)
        #expect(GradeBand(grade: 3.0) == .average)
        #expect(GradeBand(grade: 2.9) == .belowAverage)
        #expect(GradeBand(grade: 2.0) == .belowAverage)
        #expect(GradeBand(grade: 1.9) == .heavyDamage)
        #expect(GradeBand(grade: 1.0) == .heavyDamage)
    }
}
