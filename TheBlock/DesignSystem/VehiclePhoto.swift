import SwiftUI

/// A vehicle photo that loads through `ImagePipeline`. Shows the paint-chip tile (the car's listed
/// colour and an outline) while loading and when the load fails (offline, bad URL), so the layout
/// never jumps. A photo from the network fades in over 200 ms; a cached one is just there. With
/// Reduce Motion it appears without fading.
struct VehiclePhoto: View {
    let url: URL?
    /// The size the photo is drawn at, in points. The pipeline decodes to this size, not the full image.
    let size: CGSize
    /// The listed exterior colour, for the tile.
    var paint: String?
    /// The detail gallery says when a photo couldn't load and offers to try again. Rows don't: the whole row is a button.
    var offersRetry = false
    /// Spoken label. Nil hides the photo from VoiceOver (rows already read the car's title).
    var accessibilityText: String?
    var pipeline: ImagePipeline = .shared
    /// Change this value to load the photo again, for example when the network comes back.
    var reloadToken = 0

    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loaded: DecodedImage?
    @State private var loadedURL: URL?
    @State private var failed = false
    @State private var retries = 0

    var body: some View {
        ZStack {
            PhotoPlaceholder(paint: paint)
            if let image = loaded ?? cachedImage {
                Image(decorative: image.cgImage, scale: displayScale)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else if failed, offersRetry {
                PhotoFailed(paint: paint) { retries += 1 }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityIgnoresInvertColors()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityHidden(accessibilityText == nil)
        .accessibilityAction(named: "Retry photo") { if failed, offersRetry { retries += 1 } }
        .task(id: RequestID(url: url, pixels: pixelSize, reload: reloadToken, retries: retries)) { await load() }
    }

    private var spokenLabel: String {
        guard let accessibilityText else { return "" }
        return failed && loaded == nil && cachedImage == nil ? "\(accessibilityText). Photo unavailable" : accessibilityText
    }

    private var pixelSize: PixelSize { PixelSize(points: size, scale: displayScale) }

    private var cachedImage: DecodedImage? {
        url.flatMap { pipeline.cachedImage(for: $0, size: pixelSize) }
    }

    private func load() async {
        guard let url else { loaded = nil; return }
        if cachedImage != nil { return }
        // Keep the current image while the new size loads, so there is no placeholder flash.
        // A different URL clears it, since the old photo would be the wrong car.
        if loadedURL != url { loaded = nil }
        failed = false
        do {
            let image = try await pipeline.image(for: url, size: pixelSize)
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                loaded = image
                loadedURL = url
            }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private struct RequestID: Hashable {
        let url: URL?
        let pixels: PixelSize
        let reload: Int
        let retries: Int
    }
}

/// A calm failed state for the detail gallery: the outline stays, a short reason, and a 44 pt retry.
private struct PhotoFailed: View {
    let paint: String?
    let retry: () -> Void

    var body: some View {
        let ink = PaintChip.named(paint ?? "")?.outline.color ?? BlockColor.ink2
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            Text("Photo unavailable")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ink)
            Button(action: retry) {
                Label("Retry photo", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(BlockColor.surface, in: Capsule())
                    .foregroundStyle(BlockColor.accent)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("photo.retry")
        }
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The tile from the mockups: a block with a car outline. Tinted with the car's listed colour when it
/// is known (a paint chip), the neutral tile when not.
struct PhotoPlaceholder: View {
    var paint: String?

    var body: some View {
        let chip = paint.flatMap(PaintChip.named)
        GeometryReader { proxy in
            ZStack {
                chip?.color ?? BlockColor.photoTile
                Image(systemName: "car.side")
                    .font(.system(size: max(12, min(proxy.size.width, proxy.size.height) * 0.4), weight: .light))
                    .foregroundStyle(chip?.outline.color ?? BlockColor.ink2)
            }
        }
    }
}

#Preview {
    VehiclePhoto(url: nil, size: CGSize(width: 104, height: 78), accessibilityText: "Photo")
        .padding()
}
