import AuctionKit
import Foundation
import Testing
@testable import TheBlock

@MainActor
struct MyBidsTests {
    private let english = Locale(identifier: "en_CA")

    private func loadedStore(rival: Bool = false, world: StoreWorld = StoreWorld()) async -> (AuctionStore, StoreWorld) {
        let store = world.makeStore(rival: rival)
        await store.load()
        return (store, world)
    }

    /// A live lot with no reserve and room for the minimum bid, so holding it to the end wins it.
    private func noReserveLot(in store: AuctionStore) -> Vehicle? {
        store.vehicles.first { vehicle in
            let state = store.state(for: vehicle)
            guard case .live = state.phase, vehicle.reservePrice == nil else { return false }
            return state.minimumNextBid < (vehicle.buyNowPrice ?? .max)
        }
    }

    /// A live lot where the minimum bid stays under the reserve, so holding it to the end doesn't win.
    private func reserveLot(in store: AuctionStore, excluding other: Vehicle?) -> Vehicle? {
        store.vehicles.first { vehicle in
            let state = store.state(for: vehicle)
            guard case .live = state.phase, vehicle.id != other?.id, let reserve = vehicle.reservePrice else { return false }
            return state.minimumNextBid < reserve && state.minimumNextBid < (vehicle.buyNowPrice ?? .max)
        }
    }

    // MARK: Grouping

    @Test func noBidsMeansNoSectionsAndNoBadge() async {
        let (store, _) = await loadedStore()
        #expect(store.myBidsSections.isEmpty)
        #expect(store.outbidCount == 0)
    }

    @Test func aBidOnALiveLotIsWinning() async throws {
        let (store, _) = await loadedStore()
        let lot = try #require(store.liveLot())
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        let sections = store.myBidsSections
        #expect(sections.map(\.group) == [.winning])
        #expect(sections.first?.vehicles.map(\.id) == [lot.id])
        #expect(store.outbidCount == 0)
    }

    @Test func beingOutbidMovesTheLotAndCountsOnTheBadge() async throws {
        let (store, world) = await loadedStore(rival: true)
        let lot = try #require(store.liveLot(rivalAnswers: true))
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        #expect(store.outbidCount == 0)

        world.clock.advance(by: 11)
        store.tick()
        #expect(store.myBidsSections.map(\.group) == [.outbid])
        #expect(store.outbidCount == 1)

        // Bidding again takes the lead back, and the badge clears.
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        #expect(store.myBidsSections.map(\.group) == [.winning])
        #expect(store.outbidCount == 0)
    }

    @Test func buyingNowIsWon() async throws {
        let (store, _) = await loadedStore()
        let lot = try #require(store.vehicles.first { v in
            let state = store.state(for: v)
            return state.buyNowAvailable
        })
        _ = await store.buyNow(vehicleID: lot.id)
        #expect(store.myBidsSections.map(\.group) == [.won])
    }

    @Test func endedLotsSplitIntoWonAndLostOrEnded() async throws {
        let (store, world) = await loadedStore()
        let won = try #require(noReserveLot(in: store))
        let unsold = try #require(reserveLot(in: store, excluding: won))
        _ = await store.placeBid(vehicleID: won.id, amount: store.state(for: won).minimumNextBid)
        _ = await store.placeBid(vehicleID: unsold.id, amount: store.state(for: unsold).minimumNextBid)

        world.clock.advance(by: 40 * 3_600)
        store.tick()
        let sections = store.myBidsSections
        #expect(sections.map(\.group) == [.won, .lostOrEnded])
        #expect(sections[0].vehicles.map(\.id) == [won.id])
        #expect(sections[1].vehicles.map(\.id) == [unsold.id])
        #expect(store.outbidCount == 0)
    }

    @Test func lotsThatDontBelongOnMyBidsHaveNoGroup() async throws {
        let (store, _) = await loadedStore()
        // Upcoming lots (with seed pre-bids) and live lots the buyer never bid on.
        let upcoming = try #require(store.vehicles.first { if case .upcoming = store.state(for: $0).phase { true } else { false } })
        #expect(MyBidsGroup.group(for: store.state(for: upcoming)) == nil)
        let untouched = try #require(store.liveLot())
        #expect(MyBidsGroup.group(for: store.state(for: untouched)) == nil)
        let nobody = try #require(store.vehicles.first { store.state(for: $0).leader == .nobody })
        #expect(MyBidsGroup.group(for: store.state(for: nobody)) == nil)
    }

    @Test func outbidThenEndedLeavesTheBadge() async throws {
        let (store, world) = await loadedStore(rival: true)
        let lot = try #require(store.liveLot(rivalAnswers: true))
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        world.clock.advance(by: 11)
        store.tick()
        #expect(store.outbidCount == 1)

        world.clock.advance(by: 40 * 3_600)
        store.tick()
        #expect(store.outbidCount == 0)
        #expect(store.myBidsSections.map(\.group) == [.lostOrEnded])
    }

    @Test func anAlertStopsBeingTrueWhenTheLotEndsOrTheBuyerLeads() async throws {
        let (store, world) = await loadedStore(rival: true)
        let lot = try #require(store.liveLot(rivalAnswers: true))
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        #expect(!OutbidAlert.isStillTrue(store.state(for: lot)), "leading, so not outbid")
        world.clock.advance(by: 11)
        store.tick()
        #expect(OutbidAlert.isStillTrue(store.state(for: lot)))
        world.clock.advance(by: 40 * 3_600)
        store.tick()
        #expect(!OutbidAlert.isStillTrue(store.state(for: lot)))
        #expect(!OutbidAlert.isStillTrue(nil))
    }

    // MARK: Outbid center

    @Test func theCenterHoldsOneOutbidAndDropsItOnReset() async throws {
        let (store, world) = await loadedStore(rival: true)
        let center = OutbidCenter(store: store, canShow: { true })
        let lot = try #require(store.liveLot(rivalAnswers: true))
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        world.clock.advance(by: 11)
        store.tick()
        center.consume()
        #expect(center.alerts.map(\.vehicleID) == [lot.id])
        #expect(center.shownCount == 1)
        center.consume()
        #expect(center.alerts.count == 1, "the events were taken once")

        await store.resetDemo()
        #expect(center.alerts.isEmpty)
    }

    @Test func theCenterDropsOutbidsWhileTheWelcomeShows() async throws {
        let (store, world) = await loadedStore(rival: true)
        let center = OutbidCenter(store: store, canShow: { false })
        let lot = try #require(store.liveLot(rivalAnswers: true))
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        world.clock.advance(by: 11)
        store.tick()
        center.consume()
        #expect(center.alerts.isEmpty)
        #expect(store.drainEvents().isEmpty, "still taken from the store")
    }

    @Test func liveLotsAreSortedEndingSoonestFirst() async throws {
        let (store, _) = await loadedStore()
        let lots = store.vehicles.filter { v in
            guard case .live = store.state(for: v).phase else { return false }
            let state = store.state(for: v)
            return state.minimumNextBid < (v.buyNowPrice ?? .max)
        }.prefix(3)
        for lot in lots { _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid) }
        let ends = try #require(store.myBidsSections.first).vehicles.compactMap { store.windows[$0.id]?.endsAt }
        #expect(ends.count == 3)
        #expect(ends == ends.sorted())
    }

    @Test func aRelaunchKeepsMyBids() async throws {
        let (store, world) = await loadedStore()
        let lot = try #require(store.liveLot())
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        let relaunched = world.makeStore()
        await relaunched.load()
        #expect(relaunched.myBidsSections.first?.vehicles.map(\.id) == [lot.id])
    }

    @Test func resetClearsMyBids() async throws {
        let (store, _) = await loadedStore()
        let lot = try #require(store.liveLot())
        _ = await store.placeBid(vehicleID: lot.id, amount: store.state(for: lot).minimumNextBid)
        await store.resetDemo()
        #expect(store.myBidsSections.isEmpty)
    }

    // MARK: Banner and announcements

    @Test func theOutbidMessageNamesTheCarAndThePrice() async throws {
        let (store, _) = await loadedStore()
        let vehicle = try #require(store.vehicles.first)
        let alert = OutbidAlert.make(vehicle: vehicle, currentBid: 34_200, locale: english)
        #expect(alert.vehicleID == vehicle.id)
        #expect(alert.message == "You've been outbid on \(vehicle.year) \(vehicle.make) \(vehicle.model). Current bid $34,200.")
        #expect(!alert.message.contains("\u{2014}") && !alert.message.contains("\u{2013}"))
        // The short form for the biggest text sizes keeps the name and the price.
        #expect(alert.shortMessage == "Outbid on \(vehicle.year) \(vehicle.make) \(vehicle.model). Now $34,200.")
    }

    @Test func onlyTheBuyersEndedLotsAreAnnounced() async throws {
        let (store, _) = await loadedStore()
        let vehicle = try #require(store.vehicles.first)
        #expect(EndedAnnouncement.message(vehicle: vehicle, outcome: .won)?.contains("won") == true)
        #expect(EndedAnnouncement.message(vehicle: vehicle, outcome: .lostToHigherBid)?.contains("lost") == true)
        #expect(EndedAnnouncement.message(vehicle: vehicle, outcome: .soldToOther) == nil)
        #expect(EndedAnnouncement.message(vehicle: vehicle, outcome: .endedNoBids) == nil)
    }

    // MARK: Settings and first launch

    @Test func settingsOffersTheThreeProfilesAndInstantOnlyInDebug() {
        let choices = NetworkProfile.choices
        #expect(Array(choices.prefix(3)) == [.realistic, .fast, .unreliable])
        #if DEBUG
        #expect(choices.contains(.instant))
        #else
        #expect(!choices.contains(.instant))
        #endif
        for profile in NetworkProfile.allCases {
            #expect(!profile.summary.isEmpty)
        }
    }

    @Test func resetWelcomeForgetsTheSavedAnswers() throws {
        let suite = "TheBlockTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: WelcomeSetting.storageKey)
        defaults.set("compact", forKey: BrowsingView.storageKey)

        LaunchConfiguration(arguments: ["TheBlock"]).applyToDefaults(defaults)
        #expect(defaults.bool(forKey: WelcomeSetting.storageKey))

        LaunchConfiguration(arguments: ["TheBlock", "-resetWelcome"]).applyToDefaults(defaults)
        #expect(!defaults.bool(forKey: WelcomeSetting.storageKey))
        #expect(defaults.string(forKey: BrowsingView.storageKey) == nil)
    }
}
