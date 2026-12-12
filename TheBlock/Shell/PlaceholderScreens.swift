import AuctionKit
import SwiftUI

struct InventoryPlaceholder: View {
    let vehicles: [Vehicle]
    @Binding var selection: Vehicle.ID?

    var body: some View {
        List(vehicles, selection: $selection) { vehicle in
            VStack(alignment: .leading, spacing: 2) {
                Text("\(vehicle.year.formatted(.number.grouping(.never))) \(vehicle.make) \(vehicle.model)")
                    .font(.headline)
                    .foregroundStyle(BlockColor.ink)
                Text("Lot \(vehicle.lot) · \(AuctionFormat.kilometres(vehicle.odometerKm))")
                    .font(.subheadline)
                    .foregroundStyle(BlockColor.ink2)
            }
            .tag(vehicle.id)
        }
        .navigationTitle("Inventory")
        .overlay(alignment: .bottom) {
            Text("\(vehicles.count) vehicles")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(BlockColor.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassBar()
                .padding(.bottom, 8)
                .accessibilityLabel("\(vehicles.count) vehicles")
        }
    }
}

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
            VStack(spacing: 12) {
                VehiclePhoto(url: vehicle.imageURLs.first, size: CGSize(width: 320, height: 240), accessibilityText: "Photo of the \(vehicle.make) \(vehicle.model)")
                Text("\(vehicle.year.formatted(.number.grouping(.never))) \(vehicle.make) \(vehicle.model)")
                    .font(.title2.bold())
                Text(AuctionFormat.gradeText(vehicle.conditionGrade))
                    .foregroundStyle(BlockColor.ink2)
            }
            .padding()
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
