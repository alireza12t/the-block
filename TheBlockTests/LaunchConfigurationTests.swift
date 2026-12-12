import AuctionKit
import Foundation
import Testing
@testable import TheBlock

struct LaunchConfigurationTests {
    @Test func noArgumentsMeansNothingGiven() {
        let config = LaunchConfiguration(arguments: ["TheBlock"])
        #expect(config == LaunchConfiguration())
        #expect(config.networkProfile == nil)
        #expect(config.rivalEnabled == nil)
        #expect(config.fixedNow == nil)
        #expect(!config.resetLedger)
        #expect(!config.skipOnboarding)
        #expect(config.browsingView == nil)
    }

    @Test func readsEveryArgument() throws {
        let config = LaunchConfiguration(arguments: [
            "TheBlock", "-networkProfile", "unreliable", "-rival", "off", "-resetLedger",
            "-fixedNow", "2026-04-03T16:57:00Z", "-skipOnboarding", "-resetWelcome", "-resetSettings", "-browsingView", "compact",
        ])
        #expect(config.networkProfile == .unreliable)
        #expect(config.rivalEnabled == false)
        #expect(config.resetLedger)
        #expect(config.fixedNow == (try Date("2026-04-03T16:57:00Z", strategy: .iso8601)))
        #expect(config.skipOnboarding)
        #expect(config.resetWelcome)
        #expect(config.resetSettings)
        #expect(config.browsingView == .compact)
    }

    @Test(arguments: ["instant", "fast", "realistic", "unreliable"])
    func readsEveryProfile(name: String) {
        #expect(LaunchConfiguration(arguments: ["-networkProfile", name]).networkProfile?.rawValue == name)
    }

    @Test func rivalOn() {
        #expect(LaunchConfiguration(arguments: ["-rival", "on"]).rivalEnabled == true)
    }

    @Test func unreadableValuesCountAsNotGiven() {
        let config = LaunchConfiguration(arguments: ["-networkProfile", "turbo", "-rival", "maybe", "-fixedNow", "yesterday", "-browsingView", "tiny"])
        #expect(config == LaunchConfiguration())
    }

    @Test func aFlagAtTheEndHasNoValue() {
        #expect(LaunchConfiguration(arguments: ["-networkProfile"]).networkProfile == nil)
    }

    @Test func sendingHoldIsReadInDebugBuildsOnly() {
        let config = LaunchConfiguration(arguments: ["-sendingHoldMs", "3000"])
        #if DEBUG
        #expect(config.sendingTime == .milliseconds(3000))
        #else
        #expect(config.sendingTime == BidFlow.defaultSendingTime)
        #endif
        #expect(LaunchConfiguration().sendingTime == .milliseconds(600))
    }
}
