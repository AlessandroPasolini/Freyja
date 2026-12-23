import CoreImage
import Metal
import Testing
@testable import Freyja

/// Renderiza el estado del documento (selector visible, en reposo, nada pulsado) sobre la foto de referencia
/// y lo compara con el render que Pixelmator guardó dentro de `Cámara copia.pxd`.
/// Los límites salen del renderer de referencia en Python más un margen; ver ARQUITECTURA.md («Fidelidad»).
@MainActor
@Suite("Fidelidad de la pantalla principal", .tags(.fidelity))
struct MainScreenFidelityTests {
    /// También las usa el banco de la fase 2 (`RenderOptimizationBench`) como umbral de lo aceptable.
    static let regions: [FidelityRegion] = [
        FidelityRegion(name: "Total", designRect: CGRect(x: 0, y: 0, width: 720, height: 1560), limit255: 4.0),
        FidelityRegion(name: "Foto sin interfaz", designRect: CGRect(x: 0, y: 220, width: 720, height: 750), limit255: 4.0),
        FidelityRegion(name: "Barra superior", designRect: CameraShapes[.scrimTop].bounds, limit255: 4.0),
        FidelityRegion(name: "Cúpula y etiquetas", designRect: CameraShapes[.lensDialDomeLightMask].bounds, limit255: 6.0),
        FidelityRegion(name: "Barra inferior", designRect: CameraShapes[.scrimBottom].bounds, limit255: 4.0),
        FidelityRegion(name: "Obturador", designRect: CameraShapes[.shutterRim].bounds.insetBy(dx: -15, dy: -15), limit255: 6.0),
    ] + CameraControl.allCases.filter { $0.glassControl != nil }.map {
        // 6/255 y no 4: los iconos se dibujan con el SF Symbol del sistema y no con el trazado del documento.
        // Medido en el simulador (13-12-2026): modos 5,06 y ajustes 4,56, frente a 1,4 y 1,3 con el trazado (calibrate.py metrics).
        // La diferencia es solo el borde del símbolo, a menos de medio píxel del trazado de Pixelmator.
        FidelityRegion(name: $0.accessibilityLabel, designRect: $0.visualFrame.insetBy(dx: -5, dy: -5), limit255: 6.0)
    }

    @Test func designReferenceMatchesPixelmatorRender() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let renderer = CameraCompositeRenderer(device: device)
        let space = DesignSpace(pixelsPerPoint: 2, canvasSize: CameraStyleSheet.canvasSize)
        let background = try DocumentContent.backgroundPlaced(for: space)
        let composite = renderer.compose(backgroundPlacedOnCanvas: background, space: space, state: .designReference,
                                         galleryPhoto: try DocumentContent.galleryPhoto())
        let pixelmator = try Fixture.image(named: "PixelmatorReference", extension: "heic")
        expectRegionsMatch(Self.regions, rendered: composite, reference: pixelmator, space: space, context: renderer.context)
    }
}
