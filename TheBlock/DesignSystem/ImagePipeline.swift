import CoreGraphics
import Foundation
import ImageIO

/// A decoded, already downsampled image. CGImage is immutable, so sharing it is safe.
struct DecodedImage: @unchecked Sendable {
    let cgImage: CGImage
}

/// Size in pixels. Rounded up to a multiple of 32 so near-equal requests share one cache entry.
struct PixelSize: Hashable, Sendable {
    let width: Int
    let height: Int

    init(width: Int, height: Int) {
        self.width = max(1, width)
        self.height = max(1, height)
    }

    init(points: CGSize, scale: CGFloat) {
        func bucket(_ value: CGFloat) -> Int { Int((value * scale / 32).rounded(.up)) * 32 }
        self.init(width: bucket(points.width), height: bucket(points.height))
    }

    var longestSide: Int { max(width, height) }
}

/// Loads photos through the shared URL cache, downsamples them with ImageIO, keeps decoded images in an
/// NSCache and joins duplicate requests, so a fast scroll never decodes or downloads the same photo twice.
actor ImagePipeline {
    struct Key: Hashable, Sendable {
        let url: URL
        let size: PixelSize

        /// Stable text form, used as the NSCache key.
        var cacheKey: String { "\(url.absoluteString)#\(size.width)x\(size.height)" }
    }

    typealias Fetch = @Sendable (URL) async throws -> Data

    enum PipelineError: Error { case badStatus(Int), undecodable }

    static let shared: ImagePipeline = {
        let config = LaunchConfiguration.current
        if config.failPhotos { return ImagePipeline(fetch: { _ in throw URLError(.notConnectedToInternet) }) }
        if let delay = config.photoDelayMs {
            return ImagePipeline(fetch: { url in
                try await Task.sleep(for: .milliseconds(delay))
                return try await ImagePipeline.networkFetch(url)
            })
        }
        return ImagePipeline()
    }()

    /// 50 MB in memory, 300 MB on disk. Call once at launch.
    static func configureURLCache() {
        URLCache.shared = URLCache(memoryCapacity: 50 * 1024 * 1024, diskCapacity: 300 * 1024 * 1024)
    }

    private struct InFlight {
        let id: UUID
        let task: Task<DecodedImage, Error>
        var waiters = 0
    }

    // NSCache is thread-safe, so the synchronous peek can skip the actor.
    private nonisolated(unsafe) let cache = NSCache<NSString, CacheBox>()
    private var inFlight: [Key: InFlight] = [:]
    private let fetch: Fetch
    /// Count of fetches that actually started. Read by tests.
    private(set) var fetchCount = 0

    init(fetch: @escaping Fetch = ImagePipeline.networkFetch) {
        self.fetch = fetch
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    /// The decoded image if it is already in memory. No waiting, safe to call from a view body.
    nonisolated func cachedImage(for url: URL, size: PixelSize) -> DecodedImage? {
        cache.object(forKey: Key(url: url, size: size).cacheKey as NSString)?.image
    }

    func image(for url: URL, size: PixelSize) async throws -> DecodedImage {
        let key = Key(url: url, size: size)
        if let hit = cachedImage(for: url, size: size) { return hit }

        var entry = inFlight[key] ?? start(key)
        entry.waiters += 1
        inFlight[key] = entry
        let task = entry.task
        let id = entry.id

        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            // Only the last waiter to leave cancels the shared download; others keep waiting for it.
            Task { await self.leave(key, id: id) }
        }
    }

    // MARK: Internals

    private func start(_ key: Key) -> InFlight {
        fetchCount += 1
        let fetch = fetch
        let id = UUID()
        let task = Task.detached(priority: .userInitiated) { [self] in
            do {
                let data = try await fetch(key.url)
                try Task.checkCancellation()
                let image = try Self.downsample(data, to: key.size)
                await finish(key, id: id, image: image)
                return image
            } catch {
                await fail(key, id: id)
                throw error
            }
        }
        let entry = InFlight(id: id, task: task)
        inFlight[key] = entry
        return entry
    }

    private func fail(_ key: Key, id: UUID) {
        if inFlight[key]?.id == id { inFlight[key] = nil }
    }

    private func finish(_ key: Key, id: UUID, image: DecodedImage) {
        let cost = image.cgImage.width * image.cgImage.height * 4
        cache.setObject(CacheBox(image), forKey: key.cacheKey as NSString, cost: cost)
        if inFlight[key]?.id == id { inFlight[key] = nil }
    }

    /// One caller stopped waiting. When nobody is left, cancel the download.
    private func leave(_ key: Key, id: UUID) {
        guard var entry = inFlight[key], entry.id == id else { return }
        entry.waiters -= 1
        if entry.waiters <= 0 {
            entry.task.cancel()
            inFlight[key] = nil
        } else {
            inFlight[key] = entry
        }
    }

    private static func networkFetch(_ url: URL) async throws -> Data {
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw PipelineError.badStatus(http.statusCode)
        }
        return data
    }

    /// Pixel size of the source from its metadata, with the EXIF orientation applied.
    private static func sourcePixelSize(_ source: CGImageSource) -> (width: Int, height: Int)? {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else { return nil }
        let orientation = props[kCGImagePropertyOrientation] as? Int ?? 1
        return (5...8).contains(orientation) ? (h, w) : (w, h)
    }

    /// Decodes straight to the target size, never the full-size bitmap. Sized for aspect-fill: the result
    /// covers `size` on both sides and is never larger than the source.
    static func downsample(_ data: Data, to size: PixelSize) throws -> DecodedImage {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            throw PipelineError.undecodable
        }
        var maxPixel = size.longestSide
        if let src = sourcePixelSize(source) {
            let scale = min(1, max(Double(size.width) / Double(src.width), Double(size.height) / Double(src.height)))
            maxPixel = Int((scale * Double(max(src.width, src.height))).rounded(.up))
        }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            throw PipelineError.undecodable
        }
        return DecodedImage(cgImage: image)
    }
}

private final class CacheBox: @unchecked Sendable {
    let image: DecodedImage
    init(_ image: DecodedImage) { self.image = image }
}
