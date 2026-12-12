import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import TheBlock

struct ImagePipelineTests {
    static let url = URL(string: "https://example.com/a.png")!

    static func pngData(width: Int, height: Int) -> Data {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    @Test func pixelSizeRoundsUpToBuckets() {
        let size = PixelSize(points: CGSize(width: 104, height: 78), scale: 3)
        #expect(size == PixelSize(width: 320, height: 256))
        #expect(PixelSize(points: CGSize(width: 100, height: 100), scale: 2) == PixelSize(width: 224, height: 224))
        #expect(PixelSize(width: 0, height: -3).longestSide == 1)
    }

    @Test func cacheKeyCombinesURLAndSize() {
        let small = ImagePipeline.Key(url: Self.url, size: PixelSize(width: 64, height: 64))
        let big = ImagePipeline.Key(url: Self.url, size: PixelSize(width: 128, height: 96))
        #expect(small.cacheKey == "https://example.com/a.png#64x64")
        #expect(small.cacheKey != big.cacheKey)
        #expect(small != big)
    }

    @Test func downsampleHonoursTheRequestedSize() throws {
        let image = try ImagePipeline.downsample(Self.pngData(width: 800, height: 600), to: PixelSize(width: 160, height: 160))
        // Aspect fill: covers 160x160 without upscaling, so the short side is 160.
        #expect((160...162).contains(image.cgImage.height))
        #expect(image.cgImage.width >= 160 && image.cgImage.width <= 215)
    }

    @Test func wideFrameDoesNotUpscale() throws {
        let image = try ImagePipeline.downsample(Self.pngData(width: 400, height: 300), to: PixelSize(width: 800, height: 200))
        #expect(image.cgImage.width <= 400)
        let wide = try ImagePipeline.downsample(Self.pngData(width: 800, height: 600), to: PixelSize(width: 640, height: 160))
        #expect(wide.cgImage.width == 640)
        #expect(wide.cgImage.height >= 160)
    }

    @Test func downsampleRejectsGarbage() {
        #expect(throws: ImagePipeline.PipelineError.self) {
            try ImagePipeline.downsample(Data("not an image".utf8), to: PixelSize(width: 64, height: 64))
        }
    }

    @Test func duplicateRequestsShareOneFetch() async throws {
        let data = Self.pngData(width: 400, height: 300)
        let pipeline = ImagePipeline(fetch: { _ in
            try await Task.sleep(for: .milliseconds(150))
            return data
        })
        let size = PixelSize(width: 128, height: 128)
        async let a = pipeline.image(for: Self.url, size: size)
        async let b = pipeline.image(for: Self.url, size: size)
        let (first, second) = try await (a, b)
        #expect(first.cgImage === second.cgImage)
        #expect(await pipeline.fetchCount == 1)
    }

    @Test func secondRequestComesFromMemory() async throws {
        let data = Self.pngData(width: 400, height: 300)
        let pipeline = ImagePipeline(fetch: { _ in data })
        let size = PixelSize(width: 128, height: 128)
        #expect(pipeline.cachedImage(for: Self.url, size: size) == nil)
        _ = try await pipeline.image(for: Self.url, size: size)
        #expect(pipeline.cachedImage(for: Self.url, size: size) != nil)
        _ = try await pipeline.image(for: Self.url, size: size)
        #expect(await pipeline.fetchCount == 1)
        // A different size is a different entry.
        _ = try await pipeline.image(for: Self.url, size: PixelSize(width: 256, height: 256))
        #expect(await pipeline.fetchCount == 2)
    }

    @Test func failuresAreNotCachedAndCanRetry() async throws {
        let data = Self.pngData(width: 100, height: 100)
        let attempts = Counter()
        let pipeline = ImagePipeline(fetch: { _ in
            if await attempts.next() == 1 { throw URLError(.notConnectedToInternet) }
            return data
        })
        let size = PixelSize(width: 64, height: 64)
        await #expect(throws: URLError.self) { try await pipeline.image(for: Self.url, size: size) }
        _ = try await pipeline.image(for: Self.url, size: size)
        #expect(await pipeline.fetchCount == 2)
    }

    @Test func oneWaiterCancellingDoesNotStopTheOther() async throws {
        let data = Self.pngData(width: 200, height: 200)
        let pipeline = ImagePipeline(fetch: { _ in
            try await Task.sleep(for: .milliseconds(300))
            return data
        })
        let size = PixelSize(width: 64, height: 64)
        let stays = Task { try await pipeline.image(for: Self.url, size: size) }
        let leaves = Task { try await pipeline.image(for: Self.url, size: size) }
        try await Task.sleep(for: .milliseconds(100))
        leaves.cancel()
        _ = try await stays.value
        #expect(await pipeline.fetchCount == 1)
    }

    @Test func cancellingTheOnlyCallerCancelsTheFetch() async throws {
        let sawCancel = Counter()
        let pipeline = ImagePipeline(fetch: { _ in
            do { try await Task.sleep(for: .seconds(30)) } catch { _ = await sawCancel.next(); throw error }
            return Data()
        })
        let task = Task { try await pipeline.image(for: Self.url, size: PixelSize(width: 64, height: 64)) }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        _ = await task.result
        try await Task.sleep(for: .milliseconds(100))
        #expect(await sawCancel.next() == 2)
    }
}

actor Counter {
    private var value = 0
    func next() -> Int { value += 1; return value }
}
