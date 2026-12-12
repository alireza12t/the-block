import AuctionKit
import SwiftUI

struct MyBidsPlaceholder: View {
    var body: some View {
        ContentUnavailableView("No bids yet", systemImage: "hammer", description: Text("Cars you bid on show up here."))
            .navigationTitle("My bids")
    }
}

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

struct SettingsPlaceholderView: View {
    var isSheet = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        #if os(iOS)
        NavigationStack {
            content
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        #else
        content.frame(width: 420, height: 240)
        #endif
    }

    private var content: some View {
        ContentUnavailableView("Settings", systemImage: "gearshape", description: Text("Browsing view, network and demo reset arrive in a later step."))
    }
}
