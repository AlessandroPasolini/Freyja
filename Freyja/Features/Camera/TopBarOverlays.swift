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

/// Tira de filtros que despliega el primer botón de la barra superior, encima de la barra inferior.
struct FilterStrip: View {
    let model: CameraInteractionModel

    var body: some View {
        VStack(spacing: 10) {
            Text(verbatim: model.filter.displayName)
                .font(.footnote.weight(.semibold))
                .textCase(.uppercase)
                .kerning(1)
                .foregroundStyle(.white)
                .accessibilityHidden(true)
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(CameraFilter.allCases, id: \.self) { filter in
                            swatch(filter)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 3)
                }
                .scrollIndicators(.hidden)
                .onAppear { reader.scrollTo(model.filter, anchor: .center) }
            }
        }
        .padding(.vertical, 12)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Filtros"))
        .accessibilityIdentifier("camera.filterStrip")
    }

    /// El amarillo de los iconos encendidos.
    private static let selectionColor = Color(red: Double(CameraMotionTokens.activeIconColor.red),
                                              green: Double(CameraMotionTokens.activeIconColor.green),
                                              blue: Double(CameraMotionTokens.activeIconColor.blue))

    private func swatch(_ filter: CameraFilter) -> some View {
        let isSelected = filter == model.filter
        let size = CameraMotionTokens.filterSwatchSize
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button { model.selectFilter(filter) } label: {
            Image(uiImage: FilterSwatches.image(for: filter))
                .resizable()
                .frame(width: size, height: size)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(isSelected ? Self.selectionColor : .white.opacity(0.2), lineWidth: isSelected ? 2.5 : 1)
                }
        }
        .buttonStyle(.plain)
        .id(filter)
        .accessibilityLabel(Text(verbatim: filter.displayName))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("camera.filter.\(filter.rawValue)")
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
