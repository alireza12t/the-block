import AuctionKit
import Testing
@testable import TheBlock

struct TheBlockTests {
    @Test func bundledVehiclesLoad() throws {
        #expect(try VehicleLoader.loadBundled().count == 200)
    }
}
