import CoreImage
import Metal
import Testing
import UIKit
@testable import Freyja

/// Lo que la app dibuja fuera del estado del documento: botón de grabar, barras de otra proporción y símbolos propios.
@MainActor
@Suite("Render de los estados de la app", .tags(.fidelity))
struct AppStateRenderTests {
    private let space = DesignSpace(pixelsPerPoint: 2, canvasSize: CameraStyleSheet.canvasSize)

    /// Color sRGB codificado de un punto de diseño.
    private func color(at designPoint: CGPoint, in image: CIImage, context: CIContext) -> SIMD4<Float> {
        let pixel = space.pixelPoint(fromDesign: designPoint)
        var value = SIMD4<Float>(repeating: 0)
        context.render(image, toBitmap: &value, rowBytes: 16, bounds: CGRect(x: floor(pixel.x), y: floor(pixel.y), width: 1, height: 1),
                       format: .RGBAf, colorSpace: nil)
        return value
    }

    private func render(_ state: CameraSceneState) throws -> (CIImage, CIContext) {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let renderer = CameraCompositeRenderer(device: device)
        let white = CIImage(color: .white).cropped(to: space.pixelExtent)
        return (renderer.compose(backgroundPlacedOnCanvas: white, space: space, state: state), renderer.context)
    }

    @Test func videoModeShowsTheRecordButtonInsteadOfTheShutter() throws {
        var state = CameraSceneState.designReference
        state.dialPresentation = 0
        state.recordButtonAmount = 1
        let (image, context) = try render(state)
        let rim = CameraShapes[.shutterRim].bounds
        let center = color(at: CGPoint(x: rim.midX, y: rim.midY), in: image, context: context)
        #expect(center.x > 0.9 && center.y < 0.25 && center.z < 0.25, "rojo de grabar.pxd en el centro: \(center)")
    }

    @Test func barsFollowTheCaptureFrame() throws {
        var state = CameraSceneState.designReference
        state.dialPresentation = 0
        state.captureFrame = CaptureFrameGeometry.frame(longToShort: AspectRatioOption.digital.longToShort)
        let (image, context) = try render(state)
        // Con 16:9 la toma llega más arriba que la barra del documento: ahí ya se ve la imagen, sin oscurecer
        let insideFrame = color(at: CGPoint(x: 360, y: 150), in: image, context: context)
        #expect(insideFrame.x > 0.95, "\(insideFrame)")
        state.captureFrame = CaptureFrameGeometry.frame(longToShort: AspectRatioOption.social.longToShort)
        let (social, socialContext) = try render(state)
        // Con 4:5 la toma es más baja: justo encima de la barra del documento ya hay barra
        let outsideFrame = color(at: CGPoint(x: 360, y: 1150), in: social, context: socialContext)
        #expect(outsideFrame.x < 0.7, "\(outsideFrame)")
    }

    /// Las nueve opciones de la app en la hoja: todos los símbolos existen (o su reserva) y, encendida, macro se ve amarilla.
    @Test func settingsOptionsDrawTheAppGlyphsAndTurnYellowWhenOn() throws {
        let (model, clock) = makeInteractionModel()
        model.showSettingsSheet()
        model.toggleOption(SettingsSheetOption.macro.rawValue)
        var state = CameraSceneState.designReference
        state.settingsSheet = model.sceneState(at: clock.now + 1).settingsSheet
        #expect(state.settingsSheet.optionContents.count == SettingsSheetOption.allCases.count)
        let (image, context) = try render(state)
        func yellowPixels(in option: SettingsSheetOption) -> Int {
            let glyph = CameraShapes[SettingsSheetStyleSheet.options[option.rawValue].glyph.shape].bounds
            var count = 0
            for x in stride(from: glyph.minX, through: glyph.maxX, by: 1) {
                for y in stride(from: glyph.minY, through: glyph.maxY, by: 2) {
                    let sample = color(at: CGPoint(x: x, y: y), in: image, context: context)
                    if sample.x > 0.6 && sample.x - sample.z > 0.35 { count += 1 }
                }
            }
            return count
        }
        #expect(yellowPixels(in: .macro) > 20, "macro encendida, en amarillo")
        #expect(yellowPixels(in: .level) == 0, "nivel apagado, en blanco")
    }

    /// La escala del zoom (diseño v2): marca fija amarilla arriba en el centro y la lectura actual en amarillo bajo ella.
    @Test func theZoomDialDrawsAYellowCenterTickAndReadout() throws {
        var state = CameraSceneState.designReference
        state.zoomDial = ZoomDialState(zoom: 2, layout: .fallback)
        let (image, context) = try render(state)
        let tick = CameraShapes[.lensTickCenter].bounds
        let center = color(at: CGPoint(x: tick.midX, y: tick.midY), in: image, context: context)
        #expect(center.x > 0.9 && center.y > 0.7 && center.z < 0.3, "amarillo: \(center)")
        // La lectura amarilla queda bajo la marca, donde la pone el diseño v2, y la colorea
        let readoutTop = tick.minY + ZoomDialMetrics.factorOffset
        let readout = CGRect(x: tick.midX - 1, y: readoutTop, width: 2, height: DesignV2StyleSheet.Zoom.currentFactorLabel.frame.height)
        var yellowPixels = 0
        for y in stride(from: readout.minY, through: readout.maxY, by: 1) {
            let sample = color(at: CGPoint(x: readout.midX, y: y), in: image, context: context)
            if sample.x - sample.z > 0.3 { yellowPixels += 1 }
        }
        #expect(yellowPixels > 3)
    }

    /// Cada opción de la hoja tiene al menos un símbolo disponible (el pedido o su reserva), encendida y apagada.
    @Test(arguments: SettingsSheetOption.allCases)
    func everySettingsOptionHasAnAvailableSymbol(option: SettingsSheetOption) {
        for isOn in [false, true] {
            guard case .symbol(let candidates) = option.glyph(isOn: isOn) else { continue }
            #expect(NativeGlyphDrawing.firstAvailableSymbol(candidates) != nil, "\(option): \(candidates)")
        }
    }

    @Test(arguments: [GridMode.none, .fifths, .golden].map(\.symbolName)
          + FlashMode.allCases.map(\.symbolName)
          + [TopBarSymbols.filters, TopBarSymbols.aspectRatio, TopBarSymbols.livePhotoOn, TopBarSymbols.livePhotoOff, TopBarSymbols.captureSettings])
    func everyAppSymbolExistsAndDrawsAtTheDocumentSize(symbol: String) throws {
        try #require(UIImage(systemName: symbol) != nil, "SF Symbol \(symbol)")
        let device = try #require(MTLCreateSystemDefaultDevice())
        let scene = PreparedScene(space: space, context: CIContext(mtlDevice: device))
        let coverage = scene.rasterizer.coverage(.iconGrid, appSymbol: symbol)
        let document = scene.rasterizer.coverage(.iconGrid)
        #expect(coverage.extent.contains(space.pixelRect(fromDesign: CameraShapes[.iconGrid].bounds)))
        #expect(!document.extent.isEmpty)
    }
}
