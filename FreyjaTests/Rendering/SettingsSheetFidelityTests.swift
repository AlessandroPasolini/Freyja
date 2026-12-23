import CoreImage
import Metal
import Testing
@testable import Freyja

/// La hoja de ajustes se compara contra el render de `CámaraMenú.pxd`, con su propia captura aplanada de fondo
/// y a la escala de esa vista previa (4096 px de alto para 1560 pt).
@MainActor
@Suite("Fidelidad de la hoja de ajustes", .tags(.fidelity))
struct SettingsSheetFidelityTests {
    /// Límites medidos en el simulador (13-12-2026) más un margen de 1/255: hoja 7,55; asa por debajo de 6;
    /// opciones entre 11 y 14,3. Python da menos (hoja 5,02, opciones 8,51) porque dibuja los trazados del documento.
    /// La app usa el SF Symbol y la fuente del sistema, y sus bordes no caen en el mismo subpíxel. A la vista coinciden.
    /// Las opciones 4 a 6 suman además el brillo extra de las etiquetas duplicadas en el .pxd, que la app no copia.
    /// También las usa `ControlBoxTests` con las optimizaciones encendidas.
    static var regions: [FidelityRegion] {
        let sheet = [
            FidelityRegion(name: "Hoja completa", designRect: CameraShapes[.settingsSheet].bounds.insetBy(dx: -6, dy: -6), limit255: 8.5),
            FidelityRegion(name: "Asa", designRect: CameraShapes[.settingsGrabber].bounds.insetBy(dx: -8, dy: -8), limit255: 6.0),
        ]
        let options = SettingsSheetStyleSheet.options.enumerated().map { index, option in
            let frame = CameraShapes[option.circle.shape].bounds.union(CameraShapes[option.label.shape].bounds).insetBy(dx: -4, dy: -4)
            return FidelityRegion(name: "Opción \(index + 1)", designRect: frame, limit255: 15.5)
        }
        return sheet + options
    }

    @Test func settingsSheetMatchesPixelmatorRender() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let renderer = CameraCompositeRenderer(device: device)
        let pixelmator = try Fixture.image(named: "SettingsSheetReference", extension: "heic")
        let background = try Fixture.image(named: "SettingsSheetBackground", extension: "jpg")
        let pixelsPerPoint = pixelmator.extent.height / CameraStyleSheet.canvasSize.height
        let space = DesignSpace(pixelsPerPoint: pixelsPerPoint, canvasSize: CameraStyleSheet.canvasSize)
        let composite = renderer.composeSettingsSheet(over: background, space: space, state: .designReference)
        expectRegionsMatch(Self.regions, rendered: composite, reference: pixelmator, space: space, context: renderer.context)
    }
}
