import Foundation
import Testing
@testable import AuctionKit

struct FormattersTests {
    let en = Locale(identifier: "en_CA")

    @Test func theCarNameIsYearMakeModel() {
        #expect(Fixture.vehicle().name == "2020 Test Car")
        #expect(Fixture.vehicle().nameWithTrim == "2020 Test Car Base")
    }

    @Test func aCarWithoutATrimHasNoTrailingSpace() {
        #expect(Fixture.vehicle(trim: "").nameWithTrim == "2020 Test Car")
    }

    @Test func priceUsesNarrowDollarInEnglish() {
        #expect(AuctionFormat.price(34_000, locale: en) == "$34,000")
        #expect(AuctionFormat.price(34_000, locale: Locale(identifier: "en_US")) == "$34,000")
        #expect(AuctionFormat.price(0, locale: en) == "$0")
    }

    @Test func priceFollowsFrenchCanadaLayout() {
        let text = AuctionFormat.price(34_000, locale: Locale(identifier: "fr_CA"))
        #expect(text.hasSuffix("$"))
        #expect(text.contains("34"))
        #expect(!text.contains("CA"))
    }

    @Test func kilometres() {
        #expect(AuctionFormat.kilometres(246_033, locale: en) == "246,033 km")
        #expect(AuctionFormat.kilometres(850, locale: en) == "850 km")
    }

    @Test func kilometresShort() {
        #expect(AuctionFormat.kilometresShort(246_033) == "246k km")
        #expect(AuctionFormat.kilometresShort(24_534) == "25k km")
        #expect(AuctionFormat.kilometresShort(58_993) == "59k km")
        #expect(AuctionFormat.kilometresShort(999) == "999 km")
    }

    @Test func gradeText() {
        #expect(AuctionFormat.gradeText(2.0) == "Below average (2.0 of 5)")
        #expect(AuctionFormat.gradeText(4) == "Good (4.0 of 5)")
        #expect(AuctionFormat.gradeText(1.7) == "Heavy damage (1.7 of 5)")
    }

    @Test func gradeShort() {
        #expect(AuctionFormat.gradeShort(2.0) == "2.0 Below avg")
        #expect(AuctionFormat.gradeShort(3.8) == "3.8 Average")
        #expect(AuctionFormat.gradeShort(1.7) == "1.7 Heavy damage")
        #expect(AuctionFormat.gradeShort(4.0) == "4.0 Good")
    }

    @Test func gradeNeverContradictsItsBand() {
        #expect(AuctionFormat.gradeText(3.95) == "Average (3.9 of 5)")
        #expect(AuctionFormat.gradeShort(1.99) == "1.9 Heavy damage")
        #expect(AuctionFormat.gradeNumber(2.0) == "2.0")
        #expect(AuctionFormat.gradeNumber(3.8) == "3.8")
        #expect(AuctionFormat.gradeNumber(4.0) == "4.0")
        for tenth in 10...50 { #expect(AuctionFormat.gradeNumber(Double(tenth) / 10) == "\(tenth / 10).\(tenth % 10)") }
    }

    @Test func provinces() {
        #expect(Province.fullName(forCode: "ON") == "Ontario")
        #expect(Province.fullName(forCode: "qc") == "Quebec")
        #expect(Province.fullName(forCode: "XX") == nil)
        #expect(Province.code(forName: "British Columbia") == "BC")
        #expect(Province.shortCode("Nova Scotia") == "NS")
        #expect(Province.shortCode("AB") == "AB")
        #expect(Province.spokenName("MB") == "Manitoba")
        #expect(Province.spokenName("Saskatchewan") == "Saskatchewan")
    }

    @Test func everyProvinceInTheDataHasACode() throws {
        for vehicle in try VehicleLoader.loadBundled() {
            #expect(Province.code(forName: vehicle.province) != nil)
        }
    }
}
