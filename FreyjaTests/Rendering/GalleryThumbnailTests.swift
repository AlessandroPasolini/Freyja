import CoreImage
import Metal
import Testing
@testable import Freyja

/// La miniatura de la galería con fotos de cualquier proporción, como las de la fototeca.
@MainActor
@Suite("Miniatura de la galería", .tags(.fidelity))
struct GalleryThumbnailTests {
    @Test(arguments: [CGSize(width: 400, height: 100), CGSize(width: 90, height: 300), CGSize(width: 50, height: 50)])
    func photoFillsTheSlotWithoutStretching(size: CGSize) throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let context = CIContext(mtlDevice: device)
        let space = DesignSpace(pixelsPerPoint: 2, canvasSize: CameraStyleSheet.canvasSize)
        let scene = PreparedScene(space: space, context: context)
        let photo = CIImage(color: .red).cropped(to: CGRect(origin: CGPoint(x: 7, y: -3), size: size))
        let thumbnail = scene.galleryThumbnail(from: photo)
        let slot = space.pixelRect(fromDesign: CameraStyleSheet.galleryThumbnail.frame)
        #expect(thumbnail.extent.insetBy(dx: -1, dy: -1).contains(slot), "cubre el hueco")
        #expect(slot.insetBy(dx: -1, dy: -1).contains(thumbnail.extent), "y no se sale de él")
    }
}
