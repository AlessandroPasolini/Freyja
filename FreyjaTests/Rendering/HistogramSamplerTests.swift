import CoreImage
import Metal
import Testing
@testable import Freyja

/// El muestreo asíncrono da el mismo histograma que el render síncrono a un bitmap RGBA8 en sRGB que hacía antes.
@Suite("Muestreo del histograma")
struct HistogramSamplerTests {
    @Test func asynchronousSampleMatchesTheBitmapRender() async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(device.makeCommandQueue())
        let context = CIContext(mtlDevice: device, options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB)!,
            .workingFormat: NSNumber(value: CIFormat.RGBAh.rawValue),
        ])
        let photo = try Fixture.image(named: "ReferencePhoto", extension: "jpg")
        let region = CGRect(x: 40, y: 60, width: 600, height: 800).intersection(photo.extent)

        // El algoritmo anterior, tal cual
        let scale = 96 / max(region.width, region.height)
        let width = max(Int((region.width * scale).rounded()), 1), height = max(Int((region.height * scale).rounded()), 1)
        let small = photo.cropped(to: region)
            .transformed(by: CGAffineTransform(translationX: -region.minX, y: -region.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        context.render(small, toBitmap: &bytes, rowBytes: width * 4, bounds: CGRect(x: 0, y: 0, width: width, height: height),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        let expected = Histogram.compute(rgba: bytes, pixelCount: width * height)

        let sampler = HistogramSampler(context: context, commandQueue: queue)
        let sampled = await withCheckedContinuation { continuation in
            sampler.sample(photo, region: region, at: 1) { continuation.resume(returning: $0) }
        }
        #expect(sampled == expected)
    }
}
