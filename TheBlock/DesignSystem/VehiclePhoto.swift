import SwiftUI

/// A vehicle photo that loads through `ImagePipeline`. Shows the placeholder tile while loading and
/// when the load fails (offline, bad URL), so the layout never jumps.
struct VehiclePhoto: View {
    let url: URL?
    /// The size the photo is drawn at, in points. The pipeline decodes to this size, not the full image.
    let size: CGSize
    /// Spoken label. Nil hides the photo from VoiceOver (rows already read the car's title).
    var accessibilityText: String?
    var pipeline: ImagePipeline = .shared

    @Environment(\.displayScale) private var displayScale
    @State private var loaded: DecodedImage?

    var body: some View {
        ZStack {
            PhotoPlaceholder()
            if let image = loaded ?? cachedImage {
                Image(decorative: image.cgImage, scale: displayScale)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityIgnoresInvertColors()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText ?? "")
        .accessibilityHidden(accessibilityText == nil)
        .task(id: RequestID(url: url, pixels: pixelSize)) { await load() }
    }

    private var pixelSize: PixelSize { PixelSize(points: size, scale: displayScale) }

    private var cachedImage: DecodedImage? {
        url.flatMap { pipeline.cachedImage(for: $0, size: pixelSize) }
    }

    private func load() async {
        guard let url else { loaded = nil; return }
        if cachedImage != nil { return }
        loaded = nil
        loaded = try? await pipeline.image(for: url, size: pixelSize)
    }

    private struct RequestID: Hashable {
        let url: URL?
        let pixels: PixelSize
    }
}

/// The tile from the mockups: a neutral block with a car outline.
struct PhotoPlaceholder: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                BlockColor.photoTile
                Image(systemName: "car.side")
                    .font(.system(size: max(12, min(proxy.size.width, proxy.size.height) * 0.4), weight: .light))
                    .foregroundStyle(BlockColor.ink2)
            }
        }
    }
}

#Preview {
    VehiclePhoto(url: nil, size: CGSize(width: 104, height: 78), accessibilityText: "Photo")
        .padding()
}
