import Foundation
import Testing
@testable import AuctionKit

struct AuctionScheduleTests {
    /// A fixed first-launch moment. Any instant works, the schedule only uses differences.
    let anchor = Date(timeIntervalSince1970: 1_800_000_000)

    private static func utc(_ text: String) -> Date {
        try! Date.ISO8601FormatStyle().parse(text)
    }

    private static func realSchedule() throws -> AuctionSchedule {
        AuctionSchedule(vehicles: try VehicleLoader.loadBundled())
    }

    private func phaseCounts(_ windows: [AuctionWindow], at now: Date) -> [AuctionPhase: Int] {
        Dictionary(grouping: windows) { $0.phase(at: now) }.mapValues(\.count)
    }

    // MARK: Parsing

    @Test func parsesZonelessStartAsTorontoDaylightTime() {
        #expect(AuctionSchedule.parseStart("2026-04-03T13:00:00") == Self.utc("2026-04-03T17:00:00Z"))
        #expect(AuctionSchedule.parseStart("2026-03-31T09:00:00") == Self.utc("2026-03-31T13:00:00Z"))
        #expect(AuctionSchedule.parseStart("2026-04-06T20:00:00") == Self.utc("2026-04-07T00:00:00Z"))
    }

    @Test func referenceInstantIs1657UTC() {
        #expect(AuctionSchedule.referenceInstant == Self.utc("2026-04-03T16:57:00Z"))
    }

    /// DST started March 8, 2026, before the data's first start, so every start is EDT.
    @Test func everyStartInTheDataIsEDT() throws {
        let schedule = try Self.realSchedule()
        #expect(schedule.starts.count == 200)
        #expect(schedule.malformed.isEmpty)
        for start in schedule.starts.values {
            #expect(AuctionSchedule.timeZone.secondsFromGMT(for: start) == -4 * 3600)
        }
    }

    @Test(arguments: [
        "",
        "2026-04-03",
        "2026-04-03 13:00:00",
        "2026-04-03T13:00",
        "2026-04-03T13:00:00Z",
        "2026-04-03T13:00:00-04:00",
        "2026-04-03T13:00:00x",
        "2026-13-01T10:00:00",
        "2026-02-30T10:00:00",
        "2026-04-03T24:00:00",
        "not a date",
    ])
    func rejectsMalformedStart(_ text: String) {
        #expect(AuctionSchedule.parseStart(text) == nil)
    }

    @Test func malformedVehicleIsReportedNotDropped() throws {
        let json = """
        [\(Self.vehicleJSON(id: "good", start: "2026-04-03T13:00:00")),
         \(Self.vehicleJSON(id: "bad", start: "2026-04-03T13:00:00Z"))]
        """
        let schedule = AuctionSchedule(vehicles: try VehicleLoader.decode(Data(json.utf8)))
        #expect(Array(schedule.starts.keys) == ["good"])
        #expect(schedule.malformed == [MalformedAuctionStart(vehicleID: "bad", value: "2026-04-03T13:00:00Z", reason: .unreadableDate)])
        #expect(schedule.window(for: "bad", anchor: anchor) == nil)
        #expect(schedule.window(for: "good", anchor: anchor) != nil)
    }

    @Test func duplicateIDIsReportedAndFirstOneWins() throws {
        let json = """
        [\(Self.vehicleJSON(id: "same", start: "2026-04-03T13:00:00")),
         \(Self.vehicleJSON(id: "same", start: "2026-04-04T13:00:00"))]
        """
        let schedule = AuctionSchedule(vehicles: try VehicleLoader.decode(Data(json.utf8)))
        #expect(schedule.starts == ["same": AuctionSchedule.parseStart("2026-04-03T13:00:00")!])
        #expect(schedule.malformed == [MalformedAuctionStart(vehicleID: "same", value: "2026-04-04T13:00:00", reason: .duplicateID)])
    }

    /// Clocks jumped from 02:00 to 03:00 on March 8, 2026, so 02:30 never happened in Toronto.
    @Test func timeSkippedByDSTIsRejected() {
        #expect(AuctionSchedule.parseStart("2026-03-08T02:30:00") == nil)
    }

    // MARK: Windows

    @Test func windowShiftsByAnchorMinusReference() throws {
        let start = try #require(AuctionSchedule.parseStart("2026-04-03T13:00:00"))
        let window = AuctionSchedule.window(parsedStart: start, anchor: anchor)
        #expect(window.startsAt == anchor.addingTimeInterval(3 * 60))
        #expect(window.endsAt == window.startsAt.addingTimeInterval(24 * 3600))
    }

    @Test func phaseBoundariesOnAScheduledWindow() throws {
        let start = try #require(AuctionSchedule.parseStart("2026-04-02T13:00:00"))
        let window = AuctionSchedule.window(parsedStart: start, anchor: anchor)
        #expect(window.phase(at: window.startsAt.addingTimeInterval(-1)) == .upcoming)
        #expect(window.phase(at: window.startsAt) == .live)
        #expect(window.phase(at: window.endsAt.addingTimeInterval(-1)) == .live)
        #expect(window.phase(at: window.endsAt) == .ended)
    }

    @Test func endingSoonFromTheFiveMinuteMark() throws {
        let start = try #require(AuctionSchedule.parseStart("2026-04-02T13:00:00"))
        let window = AuctionSchedule.window(parsedStart: start, anchor: anchor)
        #expect(!window.isEndingSoon(at: window.endsAt.addingTimeInterval(-5 * 60)))
        #expect(window.isEndingSoon(at: window.endsAt.addingTimeInterval(-5 * 60 + 1)))
        #expect(!window.isEndingSoon(at: window.endsAt))
    }

    // MARK: The real data at launch

    @Test func phaseMixAtTheAnchor() throws {
        let windows = Array(try Self.realSchedule().windows(anchor: anchor).values)
        let counts = phaseCounts(windows, at: anchor)
        #expect(counts[.ended] == 65)
        #expect(counts[.live] == 30)
        #expect(counts[.upcoming] == 105)
    }

    @Test func threeLotsEndWithinTenMinutesAndAreAlreadyEndingSoon() throws {
        let windows = Array(try Self.realSchedule().windows(anchor: anchor).values)
        let endingWithinTen = windows.filter {
            $0.phase(at: anchor) == .live && $0.endsAt.timeIntervalSince(anchor) <= 10 * 60
        }
        #expect(endingWithinTen.count == 3)
        // All three close at 13:00 data time, 3 minutes after the anchor.
        #expect(endingWithinTen.allSatisfy { $0.endsAt == anchor.addingTimeInterval(3 * 60) })
        #expect(windows.filter { $0.isEndingSoon(at: anchor) }.count == 3)
    }

    @Test func lastAuctionEnds4Days7Hours3MinutesAfterTheAnchor() throws {
        let windows = try Self.realSchedule().windows(anchor: anchor).values
        let lastEnd = try #require(windows.map(\.endsAt).max())
        #expect(lastEnd == anchor.addingTimeInterval(((4 * 24 + 7) * 60 + 3) * 60))
    }

    @Test func mixIsTheSameForAnyAnchor() throws {
        let schedule = try Self.realSchedule()
        let other = Date(timeIntervalSince1970: 2_000_000_123)
        let counts = phaseCounts(Array(schedule.windows(anchor: other).values), at: other)
        #expect(counts == phaseCounts(Array(schedule.windows(anchor: anchor).values), at: anchor))
    }

    // MARK: Re-anchoring

    @Test func keepsTheAnchorWhileSomethingIsLive() throws {
        let schedule = try Self.realSchedule()
        let lastEnd = try #require(schedule.windows(anchor: anchor).values.map(\.endsAt).max())
        #expect(schedule.newAnchor(replacing: anchor, now: anchor) == nil)
        #expect(schedule.newAnchor(replacing: anchor, now: anchor.addingTimeInterval(2 * 86_400)) == nil)
        #expect(schedule.newAnchor(replacing: anchor, now: lastEnd.addingTimeInterval(-1)) == nil)
    }

    @Test func reanchorsOnceTheLastLotEnds() throws {
        let schedule = try Self.realSchedule()
        let lastEnd = try #require(schedule.windows(anchor: anchor).values.map(\.endsAt).max())
        #expect(schedule.newAnchor(replacing: anchor, now: lastEnd) == lastEnd)
        let weekLater = anchor.addingTimeInterval(7 * 86_400)
        #expect(schedule.newAnchor(replacing: anchor, now: weekLater) == weekLater)
    }

    /// Only happens if the device clock went back more than 3 days. Re-anchoring recovers.
    @Test func reanchorsWhenEverythingIsUpcoming() throws {
        let schedule = try Self.realSchedule()
        let firstStart = try #require(schedule.windows(anchor: anchor).values.map(\.startsAt).min())
        let now = firstStart.addingTimeInterval(-1)
        #expect(schedule.newAnchor(replacing: anchor, now: now) == now)
    }

    @Test func freshAnchorRestoresTheLaunchMix() throws {
        let schedule = try Self.realSchedule()
        let now = anchor.addingTimeInterval(10 * 86_400)
        let newAnchor = try #require(schedule.newAnchor(replacing: anchor, now: now))
        let counts = phaseCounts(Array(schedule.windows(anchor: newAnchor).values), at: now)
        #expect(counts[.live] == 30)
    }

    @Test func emptyScheduleNeverReanchors() {
        #expect(AuctionSchedule.newAnchor(windows: [], now: anchor) == nil)
        #expect(AuctionSchedule(vehicles: []).newAnchor(replacing: anchor, now: anchor) == nil)
    }

    // MARK: Helpers

    private static func vehicleJSON(id: String, start: String) -> String {
        """
        {"id": "\(id)", "vin": "VIN\(id)", "year": 2020, "make": "Honda", "model": "Civic",
         "trim": "LX", "body_style": "sedan", "exterior_color": "Blue", "interior_color": "Black",
         "engine": "2.0L", "transmission": "automatic", "drivetrain": "FWD", "odometer_km": 1000,
         "fuel_type": "gasoline", "condition_grade": 4.0, "condition_report": "Good",
         "damage_notes": [], "title_status": "clean", "province": "Ontario", "city": "Toronto",
         "auction_start": "\(start)", "starting_bid": 1000, "reserve_price": null,
         "buy_now_price": null, "images": [], "selling_dealership": "Test Motors",
         "lot": "A-1", "current_bid": null, "bid_count": 0}
        """
    }
}
