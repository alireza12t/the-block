import Foundation
import Testing
@testable import AuctionKit

struct InventoryQueryTests {
    let vehicles: [Vehicle]
    let t0 = Date(timeIntervalSince1970: 2_000_000_000)

    init() throws {
        vehicles = try VehicleLoader.loadBundled()
    }

    /// Windows: lot index decides the start, so ordering is predictable. Lots with an even index
    /// are live, a multiple of 3 upcoming, the rest ended.
    func lookups(reserveMet: @escaping @Sendable (Vehicle) -> Bool = { _ in true }) -> InventoryQuery.Lookups {
        let now = t0
        let window: @Sendable (Vehicle) -> AuctionWindow = { vehicle in
            let n = Double(Int(vehicle.lot.dropFirst(2)) ?? 0)
            switch Int(n) % 3 {
            case 0: return AuctionWindow(startsAt: now.addingTimeInterval(3_600 + n), endsAt: now.addingTimeInterval(90_000 + n))
            case 1: return AuctionWindow(startsAt: now.addingTimeInterval(-3_600), endsAt: now.addingTimeInterval(600 + n * 10))
            default: return AuctionWindow(startsAt: now.addingTimeInterval(-90_000 - n), endsAt: now.addingTimeInterval(-3_600 - n))
            }
        }
        return InventoryQuery.Lookups(
            phase: { window($0).phase(at: now) },
            window: window,
            reserveMetOrNone: reserveMet
        )
    }

    func run(_ query: InventoryQuery, reserveMet: @escaping @Sendable (Vehicle) -> Bool = { _ in true }) -> [Vehicle] {
        query.results(from: vehicles, lookups: lookups(reserveMet: reserveMet))
    }

    @Test func emptyQueryReturnsEverything() {
        #expect(run(InventoryQuery()).count == 200)
    }

    @Test func searchMatchesMakeModelTrimVinLot() throws {
        let car = vehicles[3]
        for text in [car.make, car.model, car.trim, car.vin, car.lot] where !text.isEmpty {
            let hits = run(InventoryQuery(searchText: text))
            #expect(hits.contains(car), "\(text) should find \(car.lot)")
        }
    }

    @Test func searchIsCaseAndDiacriticInsensitive() {
        let car = vehicles[0]
        let hits = run(InventoryQuery(searchText: car.make.uppercased()))
        #expect(hits.contains(car))
        let json = #"""
        [{"id":"x1","vin":"VF7TESTVIN000001","year":2020,"make":"Citroën","model":"Café Racer","trim":"Base",
        "body_style":"SUV","exterior_color":"red","interior_color":"black","engine":"1.6L","transmission":"auto",
        "drivetrain":"FWD","odometer_km":1000,"fuel_type":"gas","condition_grade":4.0,"condition_report":"ok",
        "damage_notes":[],"title_status":"clean","province":"Quebec","city":"Montreal","auction_start":"2026-04-01 09:00",
        "starting_bid":1000,"reserve_price":null,"buy_now_price":null,"images":[],"selling_dealership":"D",
        "lot":"Z-0001","current_bid":null,"bid_count":0}]
        """#
        let fixture = try! VehicleLoader.decode(Data(json.utf8))
        let l = lookups()
        for text in ["citroen", "CITROËN", "cafe", "CAFÉ racer"] {
            #expect(InventoryQuery(searchText: text).results(from: fixture, lookups: l).count == 1, "\(text)")
        }
        #expect(InventoryQuery(searchText: "peugeot").results(from: fixture, lookups: l).isEmpty)
        #expect(!run(InventoryQuery(searchText: car.vin.lowercased())).isEmpty)
    }

    @Test func searchWordsAreAllRequired() {
        let car = vehicles[1]
        let both = run(InventoryQuery(searchText: "\(car.make) \(car.model)"))
        #expect(both.contains(car))
        #expect(run(InventoryQuery(searchText: "\(car.make) zzzzzz")).isEmpty)
    }

    @Test func lotSearchIgnoresTheHyphen() {
        #expect(run(InventoryQuery(searchText: "a0004")).map(\.lot) == ["A-0004"])
        #expect(run(InventoryQuery(searchText: "A-0004")).map(\.lot) == ["A-0004"])
    }

    @Test func blankSearchIsIgnored() {
        #expect(run(InventoryQuery(searchText: "   ")).count == 200)
    }

    @Test func bodyStyleFilter() {
        let trucks = run(InventoryQuery(bodyStyles: ["Truck"]))
        #expect(trucks.count == 31)
        #expect(trucks.allSatisfy { $0.bodyStyle == "truck" })
        #expect(run(InventoryQuery(bodyStyles: ["truck", "coupe"])).count == 36)
    }

    @Test func cleanTitleOnly() {
        #expect(run(InventoryQuery(cleanTitleOnly: true)).count == 170)
    }

    @Test func hasBuyNow() {
        #expect(run(InventoryQuery(hasBuyNow: true)).count == 39)
    }

    @Test func hasBuyNowUsesTheLookup() {
        let none = InventoryQuery(hasBuyNow: true).results(
            from: vehicles,
            lookups: InventoryQuery.Lookups(phase: { _ in .live }, window: { _ in AuctionWindow(startsAt: Date(), endsAt: Date()) }, buyNowInPlay: { _ in false })
        )
        #expect(none.isEmpty)
        let taken = vehicles.first { $0.buyNowPrice != nil }!
        let inPlay = InventoryQuery(hasBuyNow: true).results(
            from: vehicles,
            lookups: InventoryQuery.Lookups(
                phase: { _ in .live },
                window: { _ in AuctionWindow(startsAt: Date(), endsAt: Date()) },
                buyNowInPlay: { $0.buyNowPrice != nil && $0.id != taken.id }
            )
        )
        #expect(inPlay.count == 38)
        #expect(!inPlay.contains { $0.id == taken.id })
    }

    @Test func onlyThePriceSortsUsePrice() {
        #expect(InventoryQuery.SortOrder.allCases.filter(\.usesPrice) == [.priceLowToHigh, .priceHighToLow])
    }

    @Test func reserveMetOrNoneUsesTheLookup() {
        let none = run(InventoryQuery(reserveMetOrNone: true), reserveMet: { _ in false })
        #expect(none.isEmpty)
        let some = run(InventoryQuery(reserveMetOrNone: true), reserveMet: { $0.reservePrice == nil })
        #expect(some.count == 60)
    }

    @Test func defaultReserveLookupTreatsNoReserveAsMet() {
        let defaults = InventoryQuery.Lookups(phase: { _ in .live }, window: { _ in AuctionWindow(startsAt: Date(), endsAt: Date()) })
        let noReserve = vehicles.first { $0.reservePrice == nil }!
        #expect(defaults.reserveMetOrNone(noReserve))
    }

    @Test func phaseSegments() {
        let l = lookups()
        for phase in AuctionPhase.allCases {
            let hits = run(InventoryQuery(phase: phase))
            #expect(!hits.isEmpty)
            #expect(hits.allSatisfy { l.phase($0) == phase })
        }
        let total = AuctionPhase.allCases.map { run(InventoryQuery(phase: $0)).count }.reduce(0, +)
        #expect(total == 200)
    }

    @Test func filtersCombine() {
        let hits = run(InventoryQuery(bodyStyles: ["suv"], cleanTitleOnly: true, hasBuyNow: true, phase: .live))
        #expect(hits.allSatisfy { $0.bodyStyle == "SUV" && $0.titleStatus == "clean" && $0.buyNowPrice != nil })
    }

    @Test func activeFilterCount() {
        #expect(InventoryQuery().activeFilterCount == 0)
        #expect(InventoryQuery(searchText: "x", phase: .live, sort: .lowestKm).activeFilterCount == 0)
        #expect(InventoryQuery(bodyStyles: ["suv", "truck"], cleanTitleOnly: true, hasBuyNow: true, reserveMetOrNone: true).activeFilterCount == 4)
    }

    @Test func endingSoonestPutsLiveFirstByEndTimeAndEndedLast() {
        let l = lookups()
        let hits = run(InventoryQuery(sort: .endingSoonest))
        let ends = hits.map { l.window($0).endsAt }
        let firstEnded = hits.firstIndex { l.phase($0) == .ended }!
        #expect(hits[..<firstEnded].allSatisfy { l.phase($0) != .ended })
        #expect(Array(ends[..<firstEnded]) == ends[..<firstEnded].sorted())
        #expect(Array(ends[firstEnded...]) == ends[firstEnded...].sorted(by: >))
    }

    @Test func endedListReadsMostRecentFirst() {
        let l = lookups()
        let ends = run(InventoryQuery(phase: .ended)).map { l.window($0).endsAt }
        #expect(ends == ends.sorted(by: >))
    }

    @Test func newestListed() {
        let l = lookups()
        let starts = run(InventoryQuery(sort: .newestListed)).map { l.window($0).startsAt }
        #expect(starts == starts.sorted(by: >))
    }

    @Test func priceSorts() {
        let price: (Vehicle) -> Int = { $0.currentBid ?? $0.startingBid }
        let low = run(InventoryQuery(sort: .priceLowToHigh)).map(price)
        let high = run(InventoryQuery(sort: .priceHighToLow)).map(price)
        #expect(low == low.sorted())
        #expect(high == high.sorted(by: >))
    }

    @Test func priceSortUsesTheInjectedPrice() {
        let l = InventoryQuery.Lookups(
            phase: { _ in .live },
            window: { _ in AuctionWindow(startsAt: Date(), endsAt: Date()) },
            currentPrice: { Int($0.lot.dropFirst(2)) ?? 0 }
        )
        let hits = InventoryQuery(sort: .priceHighToLow).results(from: vehicles, lookups: l)
        let expected = vehicles.map { Int($0.lot.dropFirst(2)) ?? 0 }.max()
        #expect(Int(hits.first?.lot.dropFirst(2) ?? "") == expected)
    }

    @Test func lowestKm() {
        let km = run(InventoryQuery(sort: .lowestKm)).map(\.odometerKm)
        #expect(km == km.sorted())
    }

    @Test func sortIsStableForEqualValues() {
        let l = InventoryQuery.Lookups(
            phase: { _ in .live },
            window: { _ in AuctionWindow(startsAt: Date(timeIntervalSince1970: 0), endsAt: Date(timeIntervalSince1970: 10)) },
            currentPrice: { _ in 100 }
        )
        let shuffled = vehicles.reversed() as [Vehicle]
        for sort in InventoryQuery.SortOrder.allCases where sort != .lowestKm {
            let hits = InventoryQuery(sort: sort).results(from: shuffled, lookups: l)
            #expect(hits.map(\.lot) == hits.map(\.lot).sorted(), "\(sort)")
        }
    }

    @Test func everySortHasATitle() {
        #expect(InventoryQuery.SortOrder.allCases.map(\.title).first == "Ending soonest")
        #expect(InventoryQuery.SortOrder.allCases.count == 5)
    }
}
