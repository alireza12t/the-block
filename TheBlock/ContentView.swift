import AuctionKit
import SwiftUI

struct ContentView: View {
    @State private var vehicleCount: Int?

    var body: some View {
        Text(label)
            .font(.title)
            .padding()
            .task {
                vehicleCount = (try? VehicleLoader.loadBundled())?.count
            }
    }

    private var label: String {
        guard let vehicleCount else { return "Loading" }
        return "\(vehicleCount) vehicles"
    }
}

#Preview {
    ContentView()
}
