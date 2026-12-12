import Foundation

public enum VehicleLoader {
    public static func decode(_ data: Data) throws -> [Vehicle] {
        try JSONDecoder().decode([Vehicle].self, from: data)
    }

    /// Loads the vehicles.json bundled with this package.
    public static func loadBundled() throws -> [Vehicle] {
        guard let url = Bundle.module.url(forResource: "vehicles", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try decode(Data(contentsOf: url))
    }
}
