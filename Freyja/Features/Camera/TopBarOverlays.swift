import SwiftUI

/// Cuadrícula de encuadre sobre la toma. Es una forma: SwiftUI la vuelve a trazar en cada paso cuando la toma cambia de tamaño.
struct FramingGrid: Shape {
    let mode: GridMode

    func path(in rect: CGRect) -> Path {
        Path { path in
            for line in GridGeometry.lines(for: mode, in: rect) {
                path.move(to: line.start)
                path.addLine(to: line.end)
            }
        }
    }
}

/// Las líneas, blancas y semitransparentes; la guía áurea, discontinua.
struct FramingGridView: View {
    let mode: GridMode

    var body: some View {
        FramingGrid(mode: mode)
            .stroke(.white.opacity(CameraMotionTokens.gridLineOpacity),
                    style: StrokeStyle(lineWidth: CameraMotionTokens.gridLineWidth,
                                       dash: mode == .golden ? CameraMotionTokens.goldenGridDash : []))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Nombre y proporción de la toma, visibles un momento tras cambiarla: el icono es el mismo para todas.
struct AspectRatioLabel: View {
    let option: AspectRatioOption

    var body: some View {
        Text(verbatim: "\(option.displayName) · \(option.ratioText)")
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(.black.opacity(0.45), in: Capsule())
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
