import Foundation
import Testing
@testable import Freyja

/// Paneles contextuales del diseño v2: el histograma, cuándo sale y qué cuenta.
@MainActor
@Suite("Histograma", .tags(.interaction))
struct HistogramPanelTests {
    @Test func theHistogramFollowsTheExposurePanelsAndStaysWhenPinned() {
        let (model, _) = makeInteractionModel()
        #expect(!model.isHistogramShown && !model.wantsHistogram, "sin panel no se mide")
        model.showParameterPanel(.whiteBalance)
        #expect(!model.isHistogramShown, "el balance de blancos no es exposición")
        model.showParameterPanel(.iso)
        #expect(model.isHistogramShown)
        model.toggleHistogramPin()
        model.hideParameterPanel()
        #expect(model.isHistogramShown, "fijado, se queda")
        model.showSettingsSheet()
        #expect(!model.isHistogramShown, "la hoja de ajustes lo tapa")
        model.hideSettingsSheet()
        model.toggleHistogramPin()
        #expect(!model.isHistogramShown)
    }

    @Test func pixelsLandInTheirBinsAndTheTallestBarIsOne() {
        // Dos píxeles negros y uno rojo puro
        let bytes: [UInt8] = [0, 0, 0, 255, 0, 0, 0, 255, 255, 0, 0, 255]
        let histogram = Histogram.compute(rgba: bytes, pixelCount: 3)
        let last = Histogram.binCount - 1
        #expect(histogram.green[0] == 1 && histogram.blue[0] == 1, "tres ceros en verde y azul: el cubo más alto")
        #expect(abs(histogram.red[0] - 2.0 / 3) < 1e-9 && abs(histogram.red[last] - 1.0 / 3) < 1e-9)
        // Luma del rojo puro: 0,2126 × 255 ≈ 54, en el cubo 6 de 32
        #expect(histogram.luminance[Int(0.2126 * 255 * Double(Histogram.binCount) / 256)] > 0)
    }

    @Test func anEmptyImageGivesAnEmptyHistogram() {
        #expect(Histogram.compute(rgba: [], pixelCount: 0) == .empty)
    }
}
