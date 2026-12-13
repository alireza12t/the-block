import AuctionKit
import Foundation
import Testing
@testable import TheBlock

private let us = Locale(identifier: "en_US")

@Suite("Motion models")
@MainActor
struct MotionTests {
    // MARK: Idea 1, the price tag

    @Test func onlyARiseGetsATag() {
        #expect(PriceTag.between(34_000, 34_500) == PriceTag(delta: 500))
        #expect(PriceTag.between(34_000, 34_500)?.text(locale: us) == "+$500 · just now")
        // First look, no change, or a drop (a reset, a new list): no tag.
        #expect(PriceTag.between(nil, 34_500) == nil)
        #expect(PriceTag.between(34_500, 34_500) == nil)
        #expect(PriceTag.between(34_500, 20_000) == nil)
    }

    // MARK: Idea 3, the countdown's form

    @Test func theCountdownTightensInSteps() {
        #expect(CountdownUrgency.of(remaining: 2 * 3_600) == .calm)
        #expect(CountdownUrgency.of(remaining: 5 * 60) == .calm)
        #expect(CountdownUrgency.of(remaining: 5 * 60 - 1) == .endingSoon)
        #expect(CountdownUrgency.of(remaining: 60) == .endingSoon)
        #expect(CountdownUrgency.of(remaining: 59.5) == .finalMinute)
        #expect(CountdownUrgency.of(remaining: 0) == .finalMinute)
    }

    @Test func theRingAndTicksDrainWithTheClock() {
        #expect(CountdownUrgency.ringFraction(remaining: 300) == 1)
        #expect(CountdownUrgency.ringFraction(remaining: 150) == 0.5)
        #expect(CountdownUrgency.ringFraction(remaining: -3) == 0)
        #expect(CountdownUrgency.ticksLeft(remaining: 60) == 60)
        #expect(CountdownUrgency.ticksLeft(remaining: 47.2) == 48)
        #expect(CountdownUrgency.ticksLeft(remaining: 0) == 0)
        #expect(CountdownUrgency.ticksLeft(remaining: 400) == 60)
    }

    @Test func voiceOverHearsTheLastMinuteInTenSecondSteps() {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        #expect(CountdownUrgency.spoken(until: now.addingTimeInterval(48), now: now) == "40 seconds")
        #expect(CountdownUrgency.spoken(until: now.addingTimeInterval(41), now: now) == "40 seconds")
        #expect(CountdownUrgency.spoken(until: now.addingTimeInterval(9), now: now) == "less than 10 seconds")
        // Above a minute it keeps naming minutes, so it changes once a minute.
        #expect(CountdownUrgency.spoken(until: now.addingTimeInterval(4 * 60 + 12), now: now) == "4 minutes")
    }

    // MARK: Idea 8, the reserve moment

    @Test func theReserveMomentIsOnlyForCarsTheBuyerBidOn() throws {
        // The test car's reserve is $30,000.
        let vehicle = try bidTestVehicle(current: 28_000, buyNow: nil)
        let at = bidTestState(vehicle).window.startsAt.addingTimeInterval(3600)
        let low = BuyerAction.bid(vehicleID: vehicle.id, amount: 28_100, at: at)
        let high = BuyerAction.bid(vehicleID: vehicle.id, amount: 30_000, at: at)
        let untouched = bidTestState(vehicle, at: at)
        let bidBelow = bidTestState(vehicle, actions: [low], at: at.addingTimeInterval(1))
        let bidAbove = bidTestState(vehicle, actions: [high], at: at.addingTimeInterval(1))
        #expect(bidBelow.reserveStatus == .notMet)
        #expect(bidAbove.reserveStatus == .met)
        #expect(ReserveLock.isMetMoment(from: untouched, to: bidAbove))
        #expect(ReserveLock.isMetMoment(from: bidBelow, to: bidAbove))
        #expect(!ReserveLock.isMetMoment(from: bidAbove, to: bidAbove))
        #expect(!ReserveLock.isMetMoment(from: bidAbove, to: bidBelow))
        #expect(!ReserveLock.isMetMoment(from: untouched, to: bidBelow))
    }

    @Test func theLockIsClosedUntilTheReserveIsMet() {
        #expect(ReserveLock.symbol(for: .notMet) == "lock.fill")
        #expect(ReserveLock.symbol(for: .met) == "lock.open.fill")
        #expect(ReserveLock.symbol(for: .noReserve) != ReserveLock.symbol(for: .notMet))
    }

    @Test func aBidThatMeetsTheReserveSaysSoInItsResult() throws {
        let vehicle = try bidTestVehicle(current: 29_900, buyNow: nil)
        let at = bidTestState(vehicle).window.startsAt.addingTimeInterval(3600)
        let action = BuyerAction.bid(vehicleID: vehicle.id, amount: 30_000, at: at)
        let receipt = BidReceipt(action: action, lot: bidTestState(vehicle, actions: [action], at: at.addingTimeInterval(1)))
        let crossed = BidCopy.successBanner(for: receipt, request: .bid(amount: 30_000), reserveWasMet: false, locale: us)
        #expect(crossed.message == "Bid placed. You're winning at $30,000. Reserve met: this car will sell.")
        let already = BidCopy.successBanner(for: receipt, request: .bid(amount: 30_000), reserveWasMet: true, locale: us)
        #expect(already.message == "Bid placed. You're winning at $30,000.")
    }

    // MARK: Idea 2, the button is the status

    @Test func theButtonSaysWhatWasSentAndWhatHappened() throws {
        let won = BidResultBanner(kind: .success, message: "", bidAmount: 34_500)
        let placed = BidResultBanner(kind: .success, message: "", bidAmount: nil)
        #expect(BidCopy.confirmedTitle(for: .bid(amount: 34_500), banner: won, locale: us) == "You're winning at $34,500")
        #expect(BidCopy.confirmedTitle(for: .bid(amount: 34_500), banner: placed, locale: us) == "Bid placed at $34,500")
        #expect(BidCopy.confirmedTitle(for: .buyNow, banner: placed, locale: us) == "You bought it")
    }

    // MARK: Idea 4, the skeleton

    @Test func theHeadlightSweepsRowsABeatApartAndStops() {
        // Row 0 starts at once, row 2 waits two beats.
        #expect(SkeletonTiming.sweepPhase(elapsed: 0, row: 0) == 0)
        #expect(SkeletonTiming.sweepPhase(elapsed: 0.2, row: 2) == nil)
        #expect(SkeletonTiming.sweepPhase(elapsed: 0.24, row: 2) == 0)
        // It crosses in the first two thirds of each pass, then rests.
        let cycle = Motion.ambientDuration
        #expect(SkeletonTiming.sweepPhase(elapsed: cycle / 3, row: 0).map { abs($0 - 0.5) < 0.0001 } == true)
        #expect(SkeletonTiming.sweepPhase(elapsed: cycle * 0.9, row: 0) == nil)
        // Never past five seconds.
        #expect(SkeletonTiming.sweepPhase(elapsed: 5, row: 0) == nil)
    }

    @Test func onlyTheTopRowsFadeIn() {
        #expect(SkeletonTiming.fadeDelay(row: 0) == 0)
        #expect(SkeletonTiming.fadeDelay(row: 3).map { abs($0 - 0.12) < 0.0001 } == true)
        #expect(SkeletonTiming.fadeDelay(row: SkeletonTiming.fadedRows) == nil)
        #expect(SkeletonTiming.quietPeriod == .milliseconds(300))
    }

    // MARK: Idea 5, paint chips

    @Test func everyColourInTheDataHasAChipWithAReadableOutline() throws {
        let vehicles = try VehicleLoader.loadBundled()
        let names = Set(vehicles.map(\.exteriorColor))
        #expect(names.count > 20)
        for name in names {
            let chip = try #require(PaintChip.named(name), "No chip for \(name)")
            #expect(PaintChip.contrast(chip.outline, chip) >= 3, "Outline on \(name)")
        }
    }

    @Test func wordsOverAPhotoSlotReadOnEveryChip() throws {
        // The card is opaque, so the paint under it doesn't change the words' contrast.
        #expect(PaintChip.contrast(PaintChip.labelInk, PaintChip.labelFill) >= 4.5)
        // In the chip's outline ink straight on the paint, the words missed 4.5:1 on some chips
        // (Grey, Orange), which is why there's a card.
        let names = Set(try VehicleLoader.loadBundled().map(\.exteriorColor))
        let onPaint = try names.map { name in
            let chip = try #require(PaintChip.named(name))
            return PaintChip.contrast(chip.outline, chip)
        }
        #expect(onPaint.contains { $0 < 4.5 })
    }

    @Test func chipsMatchTheMostSpecificWord() {
        #expect(PaintChip.named("Midnight Blue") == PaintChip.named("Dark Blue"))
        #expect(PaintChip.named("Midnight Blue") != PaintChip.named("Blue"))
        #expect(PaintChip.named("Rapid Red") == PaintChip.named("Red"))
        #expect(PaintChip.named("Burgundy") != PaintChip.named("Red"))
        #expect(PaintChip.named("Shadow Black") == PaintChip.named("black"))
        #expect(PaintChip.named("Unobtainium") == nil)
        // Dark paint gets a light outline, light paint a dark one.
        #expect(PaintChip.named("Black")!.outline == PaintChip(hex: 0xF3F4F6))
        #expect(PaintChip.named("Pearl White")!.outline == PaintChip(hex: 0x374151))
    }

    // MARK: Idea 7, offline, retry and empty

    @Test func aFailedLoadWaitsLongerEachTimeThenStops() {
        #expect(RetryBackoff.delay(afterFailures: 1) == 2)
        #expect(RetryBackoff.delay(afterFailures: 2) == 4)
        #expect(RetryBackoff.delay(afterFailures: 4) == 16)
        #expect(RetryBackoff.delay(afterFailures: 5) == nil)
        #expect(RetryBackoff.delay(afterFailures: 0) == nil)
    }

    @Test func theOfflineBannerSaysSinceWhenAndStaysShortAtBigSizes() {
        let since = Date(timeIntervalSinceReferenceDate: 0)
        let headline = OfflineBanner.headline(since: since)
        #expect(headline.hasPrefix("Offline since "))
        #expect(OfflineBanner.text(since: since, short: false) == "\(headline) Showing the last loaded auctions. Bidding is paused.")
        #expect(OfflineBanner.text(since: since, short: true) == "\(headline) Bidding is paused.")
        #expect(OfflineBanner.headline(since: nil) == "You're offline.")
    }

    @Test func offlineSinceNamesTheDayWhenItIsNotToday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let since = try Date("2026-12-12T14:05:00Z", strategy: .iso8601)
        let sameDay = since.addingTimeInterval(3600)
        let nextDay = since.addingTimeInterval(86_400)
        let today = OfflineBanner.sinceText(since, now: sameDay, calendar: calendar)
        let earlier = OfflineBanner.sinceText(since, now: nextDay, calendar: calendar)
        #expect(today == since.formatted(date: .omitted, time: .shortened))
        // Another day adds the month and day in front of the time.
        #expect(earlier.count > today.count)
    }

    // MARK: Idea 6, the updates pill

    @Test func aShiftCausedByANewRowIsNotAMove() {
        #expect(HeldOrder<Int>.changeCount(from: ["a", "b", "c"], to: ["a", "b", "c"]) == 0)
        #expect(HeldOrder<Int>.changeCount(from: ["a", "b", "c"], to: ["n", "a", "b", "c"]) == 1)
        #expect(HeldOrder<Int>.changeCount(from: ["a", "b", "c"], to: ["a", "c"]) == 1)
        // One row jumping to the top is one change, not three.
        #expect(HeldOrder<Int>.changeCount(from: ["a", "b", "c", "d"], to: ["d", "a", "b", "c"]) == 1)
        // Two rows swapping places is one move in the order.
        #expect(HeldOrder<Int>.changeCount(from: ["a", "b", "c"], to: ["b", "a", "c"]) == 1)
        #expect(HeldOrder<Int>.movedOrNew(from: ["a", "b", "c", "d"], to: ["d", "a", "x", "b", "c"]) == ["d", "x"])
    }

    @Test func theOrderHoldsWhileReadingAndTheBuyersOwnChangesShowAtOnce() {
        var held = HeldOrder<String>()
        // The first load shows at once and never waits behind a pill.
        #expect(held.resolve(latest: ["a", "b", "c"], token: "live", canApply: false) == ["a", "b", "c"])
        #expect(held.pending == 0)
        // A lot ends while the buyer is scrolled down: the rows stay, the count says so.
        #expect(held.resolve(latest: ["b", "c"], token: "live", canApply: false) == ["a", "b", "c"])
        #expect(held.pending == 1)
        // Asking again changes nothing.
        #expect(held.resolve(latest: ["b", "c"], token: "live", canApply: false) == ["a", "b", "c"])
        #expect(held.pending == 1)
        // The buyer taps the pill.
        #expect(held.apply(["c", "b", "n"]) == ["c", "n"])
        #expect(held.shown == ["c", "b", "n"])
        #expect(held.pending == 0)
        // The buyer changes the search: no waiting.
        #expect(held.resolve(latest: ["z"], token: "live bmw", canApply: false) == ["z"])
        #expect(held.pending == 0)
        // Idle at the top: live changes apply on their own.
        #expect(held.resolve(latest: ["y", "z"], token: "live bmw", canApply: true) == ["y", "z"])
        #expect(held.pending == 0)
    }
}
