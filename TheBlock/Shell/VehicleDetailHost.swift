import AuctionKit
import SwiftUI

/// The detail column: the chosen lot, or a prompt to pick one. The `id` gives each lot a fresh screen.
struct VehicleDetailHost: View {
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
