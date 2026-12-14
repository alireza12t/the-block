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
            PhotoPlaceholder(paint: paint, isLoading: isLoading)
            if let image = loaded ?? cachedImage {
                Image(decorative: image.cgImage, scale: displayScale)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else if showsFailure {
                PhotoFailed(paint: paint) { retries += 1 }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityIgnoresInvertColors()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityHidden(accessibilityText == nil)
        .accessibilityActions {
            if showsFailure {
                Button("Retry photo") { retries += 1 }
            }
        }
        .task(id: RequestID(url: url, pixels: pixelSize, reload: reloadToken, retries: retries)) { await load() }
    }

    /// Waiting on a photo that is on its way: the car on the chip breathes. Not once it failed (rows
    /// show the bare chip then), and not for a car with no photo at all.
    private var isLoading: Bool { url != nil && !failed && loaded == nil && cachedImage == nil }

    private var showsFailure: Bool { failed && offersRetry && loaded == nil && cachedImage == nil }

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
            withAnimation(reduceMotion ? nil : Motion.photoFade) {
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

/// A calm failed state for the detail gallery: the outline stays, and a small card with a short
/// reason and a 44 pt retry. The card is its own solid colour, so its words read at 4.5:1 or more on
/// every paint chip (`PaintChip.labelInk` on `PaintChip.labelFill`).
private struct PhotoFailed: View {
    let paint: String?
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 2) {
            Text("Photo unavailable")
                .font(.subheadline.weight(.semibold))
            Button(action: retry) {
                Label("Retry photo", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .underline()
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("photo.retry")
        }
        .foregroundStyle(PaintChip.labelInk.color)
        // The photo is a fixed box, so the card's text stops growing at the largest standard size.
        // VoiceOver still reads "Photo unavailable" in the photo's label at any size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.top, 10)
        .padding(.horizontal, 6)
        .background(PaintChip.labelFill.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        // An edge, so the card still shows on white paint.
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PaintChip.labelInk.color.opacity(0.3)) }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 16)
    }
}

/// The tile from the mockups: a block with a car outline. Tinted with the car's listed colour when it
/// is known (a paint chip), the neutral tile when not. While `isLoading` the car breathes slowly, so
/// the chip reads as a photo on its way rather than the picture itself.
struct PhotoPlaceholder: View {
    var paint: String?
    var isLoading = false

    var body: some View {
        let chip = paint.flatMap(PaintChip.named)
        GeometryReader { proxy in
            ZStack {
                chip?.color ?? BlockColor.photoTile
                Image(systemName: "car.side")
                    .font(.system(size: max(12, min(proxy.size.width, proxy.size.height) * 0.4), weight: .light))
                    .foregroundStyle(chip?.outline.color ?? BlockColor.ink2)
                    .symbolLoading(isActive: isLoading)
            }
        }
    }
}

#Preview {
    VehiclePhoto(url: nil, size: CGSize(width: 104, height: 78), accessibilityText: "Photo")
        .padding()
}
