import AuctionKit
import Foundation
import Testing
@testable import TheBlock

struct SavedSettingsTests {
    private func makeSettings() throws -> SavedSettings {
        let defaults = try #require(UserDefaults(suiteName: "TheBlockTests-\(UUID().uuidString)"))
        return SavedSettings(defaults: defaults)
    }

    @Test func nothingIsSavedAtFirst() throws {
        let settings = try makeSettings()
        #expect(settings.networkProfile == nil)
        #expect(settings.rivalEnabled == nil)
    }

    @Test func roundTrips() throws {
        let settings = try makeSettings()
        settings.networkProfile = .unreliable
        settings.rivalEnabled = false
        #expect(settings.networkProfile == .unreliable)
        #expect(settings.rivalEnabled == false)
    }

    @Test func clearForgetsEverything() throws {
        let settings = try makeSettings()
        settings.networkProfile = .fast
        settings.rivalEnabled = true
        settings.clear()
        #expect(settings.networkProfile == nil)
        #expect(settings.rivalEnabled == nil)
    }
}
