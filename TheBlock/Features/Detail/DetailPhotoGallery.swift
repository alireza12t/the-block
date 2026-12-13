import SwiftUI

/// Paged photos with arrow buttons (swiping works too), a "2 / 4" indicator and the placeholder tile
/// while a photo loads or when it can't (offline).
struct DetailPhotoGallery: View {
    let urls: [URL]
    let title: String
    /// The listed exterior colour, for the tile while a photo loads.
    var paint: String?
    /// Change to load photos again, for example when the connection comes back.
    let reloadToken: Int
    /// Width over height. Wider than 4:3 keeps the photo short when the screen has little height.
    var aspectRatio: CGFloat = 4 / 3

    @State private var page: Int? = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var current: Int { min(max(page ?? 0, 0), max(urls.count - 1, 0)) }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    if urls.isEmpty {
                        PhotoPlaceholder(paint: paint)
                            .frame(width: width, height: proxy.size.height)
                            .accessibilityLabel("No photos for \(title)")
                    }
                    ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                        VehiclePhoto(
                            url: url,
                            size: CGSize(width: width, height: proxy.size.height),
                            paint: paint,
                            offersRetry: true,
                            accessibilityText: "Photo \(index + 1) of \(urls.count), \(title)",
                            reloadToken: reloadToken
                        )
                        .accessibilityHidden(index != current)
                        .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page)
            .overlay { arrows }
            .overlay(alignment: .bottomTrailing) { indicator }
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private var arrows: some View {
        HStack {
            if current > 0 { arrow("chevron.left", label: "Previous photo", to: current - 1) }
            Spacer()
            if current < urls.count - 1 { arrow("chevron.right", label: "Next photo", to: current + 1) }
        }
        .padding(8)
    }

    private func arrow(_ symbol: String, label: String, to target: Int) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { page = target }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.55), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder private var indicator: some View {
        if urls.count > 1 {
            Text("\(current + 1) / \(urls.count)")
                .font(.footnote.weight(.semibold).monospacedDigit())
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.black.opacity(0.6), in: Capsule())
                .padding(12)
                .accessibilityHidden(true)
        }
    }
}
