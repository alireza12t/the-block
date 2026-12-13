import AuctionKit
import SwiftUI

/// The detail column: the chosen lot, or a prompt to pick one. The `id` gives each lot a fresh screen.
struct VehicleDetailHost: View {
    let vehicle: Vehicle?
    /// The list the lot was opened from. The same lot in another list is another screen.
    let stack: ShellSection

    var body: some View {
        if let vehicle {
            VehicleDetailView(vehicle: vehicle, stack: stack)
                .id(DetailKey(stack: stack, lotID: vehicle.id))
        } else {
            ContentUnavailableView("Select a car", systemImage: "car.side")
        }
    }
}
