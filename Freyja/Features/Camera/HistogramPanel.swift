import SwiftUI

/// Hueco «Main 1» de los paneles contextuales (diseño v2, Contextual.pxd) con el histograma. Los huecos Main son
/// oscuros; los Special, de cristal claro, aún no tienen herramienta. El panel sale mientras se ajusta la exposición y
/// se queda si se fija con el icono de la esquina.
struct HistogramPanel: View {
    let model: CameraInteractionModel
    /// Puntos de vista por punto de diseño.
    let scale: CGFloat

    private typealias Tokens = DesignV2StyleSheet.Contextual

    var body: some View {
        let slot = Tokens.main1
        ZStack(alignment: .topLeading) {
            slot.roundedRectangle(scale: scale)
                .fill(Color(designRGBA: slot.color).opacity(slot.opacity))
                .frame(width: slot.frame.width * scale, height: slot.frame.height * scale)
            Text("Histograma")
                .font(.system(size: Tokens.title.size * scale, weight: Tokens.title.weight.fontWeight))
                .foregroundStyle(Color(.sRGB, white: Tokens.title.gray, opacity: Tokens.title.opacity))
                .frame(width: Tokens.title.frame.width * scale, height: Tokens.title.frame.height * scale)
                .position(local(center: Tokens.title.frame))
                .accessibilityAddTraits(.isHeader)
            HistogramChart(histogram: model.histogram)
                .frame(width: chartFrame.width * scale, height: chartFrame.height * scale)
                .position(local(center: chartFrame))
                .accessibilityHidden(true)
            pinButton
        }
        .frame(width: slot.frame.width * scale, height: slot.frame.height * scale, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Histograma"))
        .accessibilityIdentifier("camera.histogramPanel")
    }

    /// El gráfico ocupa la zona de contenido del documento por debajo del título.
    private var chartFrame: CGRect {
        let content = Tokens.mainContent.frame
        let top = Tokens.title.frame.maxY
        return CGRect(x: content.minX, y: top, width: content.width, height: content.maxY - top)
    }

    /// El documento pide un icono de fijar pero no lo dibuja: va en la esquina, a la altura del título y con su cuerpo.
    private var pinButton: some View {
        let isPinned = model.isHistogramPinned
        let slot = Tokens.main1.frame
        let side = max(Tokens.title.frame.height * scale, CameraControl.minimumHitSize)
        let inset = Tokens.mainContent.frame.minX - slot.minX
        return Button { model.toggleHistogramPin() } label: {
            Image(systemName: isPinned ? "pin.fill" : "pin")
                .font(.system(size: Tokens.title.size * scale))
                .foregroundStyle(isPinned ? Color(designRGBA: CameraMotionTokens.activeIconColor) : .white)
                .frame(width: side, height: side)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Fijar histograma"))
        .accessibilityValue(isPinned ? Text("Activado") : Text("Desactivado"))
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier("camera.histogramPin")
        .position(x: (slot.width - inset) * scale - side / 2, y: (Tokens.title.frame.midY - slot.minY) * scale)
    }

    private func local(center rect: CGRect) -> CGPoint {
        let slot = Tokens.main1.frame
        return CGPoint(x: (rect.midX - slot.minX) * scale, y: (rect.midY - slot.minY) * scale)
    }
}

/// Barras gruesas de los cuatro canales en un solo gráfico: la luminancia en gris detrás y el rojo, el verde y el azul
/// sumando luz encima, de modo que donde coinciden se ve blanco.
struct HistogramChart: View {
    let histogram: Histogram

    var body: some View {
        Canvas { context, size in
            let count = Histogram.binCount
            let slot = size.width / CGFloat(count)
            let barWidth = slot * CameraMotionTokens.histogramBarFill
            func bars(_ values: [Double], color: Color) {
                var path = Path()
                for (index, value) in values.enumerated() where value > 0 {
                    let height = CGFloat(value) * size.height
                    path.addRect(CGRect(x: CGFloat(index) * slot + (slot - barWidth) / 2, y: size.height - height,
                                        width: barWidth, height: height))
                }
                context.fill(path, with: .color(color))
            }
            bars(histogram.luminance, color: .white.opacity(CameraMotionTokens.histogramLuminanceOpacity))
            context.blendMode = .plusLighter
            bars(histogram.red, color: Color(.sRGB, red: 1, green: 0, blue: 0))
            bars(histogram.green, color: Color(.sRGB, red: 0, green: 1, blue: 0))
            bars(histogram.blue, color: Color(.sRGB, red: 0, green: 0, blue: 1))
        }
    }
}
