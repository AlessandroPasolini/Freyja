import CoreGraphics
import CoreImage
@testable import Freyja

/// Foto y avatar del documento (capas 68 y 26 de Cámara copia.pxd), que `generate.py` deja en Fixtures/.
/// La app ya no los lleva: muestra la cámara y la última foto de la fototeca. Las pruebas de fidelidad los
/// necesitan para recomponer la pantalla tal como la dibujó Pixelmator.
enum DocumentContent {
    /// La foto con la misma colocación que en el documento (más ancha que el lienzo).
    static func backgroundPlaced(for space: DesignSpace) throws -> CIImage {
        let photo = try Fixture.image(named: "ReferencePhoto", extension: "jpg")
        let target = space.pixelRect(fromDesign: CameraStyleSheet.referencePhotoFrame)
        return photo
            .transformed(by: CGAffineTransform(scaleX: target.width / photo.extent.width, y: target.height / photo.extent.height))
            .transformed(by: CGAffineTransform(translationX: target.minX - photo.extent.minX, y: target.minY - photo.extent.minY))
    }

    static func galleryPhoto() throws -> GalleryPhoto {
        GalleryPhoto(identifier: "GalleryThumbnail", image: try Fixture.image(named: "GalleryThumbnail", extension: "png"))
    }
}
