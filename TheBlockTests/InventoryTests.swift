import AuctionKit
import Foundation
import Testing
@testable import TheBlock

@MainActor
struct InventoryTests {
    private let english = Locale(identifier: "en_CA")

    // MARK: Countdown text

    @Test func shortCountdownUsesTheTwoBiggestUnits() {
        #expect(CountdownFormat.short(42) == "42s")
        #expect(CountdownFormat.short(3 * 60 + 12) == "3m 12s")
        #expect(CountdownFormat.short(12 * 60 + 40) == "12m 40s")
        #expect(CountdownFormat.short(3_600 + 5 * 60 + 30) == "1h 05m")
        #expect(CountdownFormat.short(2 * 86_400 + 3 * 3_600) == "2d 3h")
        #expect(CountdownFormat.short(-5) == "0s")
    }

    @Test func spokenCountdownIsRoundedDownToTheMinute() {
        #expect(CountdownFormat.spoken(12 * 60 + 59, locale: english) == "12 minutes")
        #expect(CountdownFormat.spoken(59, locale: english) == "less than a minute")
        #expect(CountdownFormat.spoken(3_600 + 5 * 60, locale: english) == "1 hour, 5 minutes")
        // The same minute gives the same words, so VoiceOver isn't told again every second.
        #expect(CountdownFormat.spoken(12 * 60 + 1, locale: english) == CountdownFormat.spoken(12 * 60 + 59, locale: english))
    }

    // MARK: Row wording

    private func content(for vehicle: Vehicle, in store: AuctionStore) -> LotRowContent {
        LotRowContent(vehicle: vehicle, state: store.state(for: vehicle), locale: english)
    }

    private func loadedStore() async -> AuctionStore {
        let store = StoreWorld().makeStore()
        await store.load()
        return store
    }

    @Test func aRowReadsInFullWords() async throws {
        let store = await loadedStore()
        let vehicle = try #require(store.vehicles.first { v in
            let state = store.state(for: v)
            return state.reserveStatus == .met && state.currentBid != nil
        })
        let row = content(for: vehicle, in: store)
        #expect(row.condition.hasPrefix("Condition: "))
        #expect(row.condition.contains("of 5)"))
        #expect(row.reserve == "Reserve met: this car will sell")
        #expect(["Current bid", "Final bid", "Highest pre-bid"].contains(row.priceLabel))
        let label = row.accessibilityLabel(timeText: "12 minutes left")
        #expect(label.contains(row.title))
        #expect(label.contains("kilometres"))
        #expect(label.contains("12 minutes left"))
        #expect(label.contains("Reserve met"))
        #expect(!label.contains("·"))
        // Status first, lot number last.
        #expect(label.hasPrefix(row.state.statusKind.word))
        #expect(label.hasSuffix("Lot \(vehicle.lot)"))
    }

    @Test func aLotWithNoBidsSaysStartingBid() async throws {
        let store = await loadedStore()
        let vehicle = try #require(store.vehicles.first { store.state(for: $0).currentBid == nil })
        let row = content(for: vehicle, in: store)
        #expect(row.priceLabel == "Starting bid")
        #expect(row.bids == "No bids yet")
    }

    @Test func anUpcomingLotWithBidsUsesTheDetailScreensPreBidWords() async throws {
        let store = await loadedStore()
        let vehicle = try #require(store.vehicles.first { v in
            let state = store.state(for: v)
            if case .upcoming = state.phase { return state.bidCount > 0 }
            return false
        })
        let row = content(for: vehicle, in: store)
        let state = store.state(for: vehicle)
        #expect(row.priceLabel == DetailCopy.priceLabel(for: state))
        #expect(row.bids == DetailCopy.plural(state.bidCount, "pre-bid"))
        #expect(DetailCopy.bidSummary(for: state).hasPrefix(row.bids))
    }

    @Test func aLotBoughtWithBuyNowNeverSaysNoBidsYet() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let lot = try #require(store.vehicles.first { v in
            let state = store.state(for: v)
            if case .live = state.phase { return state.buyNowAvailable && state.leader != .buyer }
            return false
        })
        _ = await store.buyNow(vehicleID: lot.id)
        let state = store.state(for: lot)
        #expect(state.isBought)
        let row = content(for: lot, in: store)
        #expect(row.priceLabel == "Bought for")
        #expect(row.bids == "Bought with Buy now")
        #expect(row.compactReserveAndBids.hasSuffix("Bought with Buy now"))
        #expect(row.accessibilityLabel(timeText: nil).contains("Bought with Buy now"))
        #expect(DetailCopy.bidSummary(for: state) == "Bought with Buy now")
    }

    @Test func salvageAndRebuiltTitlesAreWarnedAboutAndCleanOnesAreNot() async throws {
        let store = await loadedStore()
        let salvage = try #require(store.vehicles.first { $0.titleStatus == "salvage" })
        let clean = try #require(store.vehicles.first { $0.titleStatus == "clean" })
        #expect(content(for: salvage, in: store).titleWarning == "Salvage title")
        #expect(content(for: salvage, in: store).accessibilityLabel(timeText: nil).contains("Warning: Salvage title"))
        #expect(content(for: clean, in: store).titleWarning == nil)
    }

    @Test func compactUsesTheShortForms() async throws {
        let store = await loadedStore()
        let vehicle = try #require(store.vehicles.first { $0.odometerKm > 100_000 && $0.conditionGrade < 3 && $0.conditionGrade >= 2 })
        let details = content(for: vehicle, in: store).compactDetails
        #expect(details.contains("k km"))
        #expect(details.contains("Below avg"))
    }

    // MARK: Segments

    private func results(_ store: AuctionStore, _ query: InventoryQuery) -> InventoryResults {
        InventoryResults(vehicles: store.vehicles, facts: store.listFacts.byID, prices: store.listPrices.byID, query: query)
    }

    @Test func segmentCountsMatchThePlan() async {
        let store = await loadedStore()
        let found = results(store, InventoryQuery(phase: .live))
        #expect(found.count(.live) == 30)
        #expect(found.count(.upcoming) == 105)
        #expect(found.count(.ended) == 65)
        #expect(found.shown.count == 30)
    }

    @Test func searchStaysInTheSegmentButCountsTheOthers() async throws {
        let store = await loadedStore()
        let upcoming = try #require(store.vehicles.first { store.state(for: $0).phase.kind == .upcoming })
        let found = results(store, InventoryQuery(searchText: upcoming.vin, phase: .live))
        #expect(found.shown.isEmpty)
        #expect(found.count(.upcoming) == 1)
    }

    @Test func aLotMovesToEndedWhenItIsBought() async throws {
        let world = StoreWorld()
        let store = world.makeStore()
        await store.load()
        let vehicle = try #require(store.vehicles.first { store.state(for: $0).buyNowAvailable })
        let before = results(store, InventoryQuery(phase: .live))
        #expect(before.shown.contains { $0.id == vehicle.id })
        _ = await store.buyNow(vehicleID: vehicle.id)
        let after = results(store, InventoryQuery(phase: .live))
        #expect(!after.shown.contains { $0.id == vehicle.id })
        #expect(results(store, InventoryQuery(phase: .ended)).shown.contains { $0.id == vehicle.id })
        #expect(after.count(.live) == before.count(.live) - 1)
    }

    @Test func reserveFilterUsesTheLotState() async {
        let store = await loadedStore()
        let found = results(store, InventoryQuery(reserveMetOrNone: true, phase: .live))
        #expect(found.shown.allSatisfy { store.state(for: $0).reserveStatus != .notMet })
    }

    @Test func buyNowFilterUsesWhetherItCanStillBeTaken() async throws {
        let store = await loadedStore()
        let found = results(store, InventoryQuery(hasBuyNow: true, phase: .ended))
        #expect(found.shown.allSatisfy { store.state(for: $0).buyNowPriceInPlay != nil })
        let live = results(store, InventoryQuery(hasBuyNow: true, phase: .live))
        #expect(!live.shown.isEmpty)
    }

    // MARK: Prefetch

    @Test func prefetchLooksAtTheNextSixRows() async {
        let store = await loadedStore()
        let rows = Array(store.vehicles.prefix(20))
        let urls = PrefetchPlan.urls(after: 2, in: rows)
        #expect(urls == rows[3...8].compactMap { $0.imageURLs.first })
        #expect(PrefetchPlan.urls(after: 18, in: rows).count == 1)
        #expect(PrefetchPlan.urls(after: 19, in: rows).isEmpty)
    }

    @Test func comfortablePhotoMatchesTheRowWidth() {
        #expect(RowLayout.comfortable.photoSize(listWidth: 0) == nil)
        #expect(RowLayout.comfortable.photoSize(listWidth: 393) == CGSize(width: 361, height: 203))
        #expect(RowLayout.compact.photoSize(listWidth: 393) == CGSize(width: 72, height: 54))
        #expect(RowLayout.stacked.photoSize(listWidth: 393) == nil)
        #expect(RowLayout.resolve(.compact, dynamicType: .accessibility3) == .stacked)
        #expect(RowLayout.resolve(.compact, dynamicType: .large) == .compact)
    }
}
