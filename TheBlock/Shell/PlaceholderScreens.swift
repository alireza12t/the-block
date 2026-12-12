import AuctionKit
import SwiftUI

struct DetailPlaceholder: View {
    let vehicle: Vehicle?

    var body: some View {
        if let vehicle {
            VehicleDetailView(vehicle: vehicle)
                .id(vehicle.id)
        } else {
            ContentUnavailableView("Select a car", systemImage: "car.side")
        }
    }
}
