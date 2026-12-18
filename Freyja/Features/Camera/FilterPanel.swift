import SwiftUI

/// Selector de filtros del diseño v2 (Filters.pxd). Lo abre el primer botón de la barra superior y ocupa el sitio de la
/// barra inferior, como el panel de parámetro: «‹» para volver, el nombre del filtro, un carrusel con el anterior, el
/// elegido y el siguiente, y «Personalizar», que todavía no hace nada.
struct FilterPanel: View {
    let model: CameraInteractionModel
    /// Puntos de vista por punto de diseño.
    let scale: CGFloat
    var layout = ParameterPanelLayout()

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Desplazamiento del carrusel mientras se arrastra, en puntos de diseño.
    @State private var dragOffset: CGFloat = 0

    private typealias Tokens = DesignV2StyleSheet.Filters
    private static let filters = CameraFilter.allCases

    var body: some View {
        let frame = layout.frame
        ZStack(alignment: .topLeading) {
            BottomPanelBackground(model: model, frame: frame, scale: scale)
            backButton
            title
            carousel
            customizeButton
        }
        .frame(width: frame.width * scale, height: frame.height * scale, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Filtros"))
        .accessibilityIdentifier("camera.filterStrip")
        .accessibilityAction(.escape) { model.hideFilterStrip() }
    }

    // MARK: - Fila superior

    private var backButton: some View {
        let shape = Tokens.backButton
        let tint = DesignV2StyleSheet.Config.backButtonTint
        return Button { model.hideFilterStrip() } label: {
            ZStack {
                Circle()
                    .fill(Color(designRGBA: tint.color).opacity(tint.opacity))
                    .frame(width: shape.frame.width * scale, height: shape.frame.height * scale)
                Image(systemName: "chevron.left")
                    .font(.system(size: Tokens.backGlyph.frame.height * scale, weight: .semibold))
                    .foregroundStyle(Color(designRGBA: Tokens.backGlyph.color).opacity(Tokens.backGlyph.opacity))
            }
            .frame(width: max(shape.frame.width * scale, CameraControl.minimumHitSize),
                   height: max(shape.frame.height * scale, CameraControl.minimumHitSize))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Cerrar filtros"))
        .accessibilityIdentifier("camera.filterBack")
        .position(local(center: shape.frame))
    }

    /// El nombre del filtro, centrado sobre el carrusel. El documento lo guarda como trazado: el cuerpo sale del alto
    /// de su tinta.
    private var title: some View {
        let glyph = Tokens.title
        let size = DesignTextMetrics.fontSize(glyphHeight: glyph.frame.height, sample: "[Nombre del filtro]", weight: .regular)
        return Text(verbatim: model.filter.displayName)
            .font(.system(size: size * scale))
            .foregroundStyle(Color(designRGBA: glyph.color).opacity(glyph.opacity))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(reduceMotion ? .opacity : .interpolate)
            .frame(width: glyph.frame.width * scale)
            .position(local(center: glyph.frame))
            .accessibilityHidden(true)
    }

    // MARK: - Carrusel

    /// Separación entre miniaturas del documento, centro a centro.
    private var step: CGFloat { Tokens.currentThumbnail.frame.midX - Tokens.previousThumbnail.frame.midX }

    /// Todas las miniaturas en fila, con la elegida en el hueco central. Las de los lados se apagan hacia fuera, como
    /// el degradado del documento; arrastrar recorre la fila y al soltar se queda en la más cercana.
    private var carousel: some View {
        let current = Tokens.currentThumbnail
        let selected = Self.filters.firstIndex(of: model.filter) ?? 0
        let outer = Tokens.nextThumbnail.frame.maxX - Tokens.previousThumbnail.frame.minX
        let band = CGRect(x: current.frame.midX - outer / 2, y: current.frame.minY, width: outer, height: current.frame.height)
        let fade = (current.frame.minX - band.minX) / band.width
        return ZStack {
            ForEach(Self.filters.indices, id: \.self) { index in
                let offset = CGFloat(index - selected) * step + dragOffset
                if abs(offset) < outer {
                    thumbnail(Self.filters[index], shape: current, isSelected: index == selected)
                        .offset(x: offset * scale)
                }
            }
        }
        .frame(width: band.width * scale, height: band.height * scale)
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: fade),
                                   .init(color: .black, location: 1 - fade), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .contentShape(Rectangle())
        .gesture(carouselDrag(selected: selected))
        .position(local(center: band))
        .accessibilityElement()
        .accessibilityLabel(Text("Filtro"))
        .accessibilityValue(Text(verbatim: model.filter.displayName))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: select(selected + 1)
            case .decrement: select(selected - 1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("camera.filterCarousel")
    }

    private func thumbnail(_ filter: CameraFilter, shape: DesignV2Shape, isSelected: Bool) -> some View {
        Image(uiImage: FilterSwatches.image(for: filter))
            .resizable()
            .frame(width: shape.frame.width * scale, height: shape.frame.height * scale)
            .clipShape(shape.roundedRectangle(scale: scale))
            .onTapGesture { select(Self.filters.firstIndex(of: filter) ?? 0) }
    }

    private func carouselDrag(selected: Int) -> some Gesture {
        DragGesture(minimumDistance: CameraMotionTokens.filterCarouselDragThreshold)
            .onChanged { drag in dragOffset = drag.translation.width / scale }
            .onEnded { drag in
                let steps = Int((-drag.predictedEndTranslation.width / scale / step).rounded())
                let target = min(max(selected + steps, 0), Self.filters.count - 1)
                // Lo que quede de arrastre se reparte en la animación hasta el nuevo centro
                dragOffset += CGFloat(target - selected) * step
                model.selectFilter(Self.filters[target])
                withAnimation(reduceMotion ? nil : .motion(CameraMotionTokens.filterCarouselSettle)) { dragOffset = 0 }
            }
    }

    private func select(_ index: Int) {
        guard Self.filters.indices.contains(index) else { return }
        withAnimation(reduceMotion ? nil : .motion(CameraMotionTokens.filterCarouselSettle)) {
            model.selectFilter(Self.filters[index])
        }
    }

    // MARK: - Personalizar

    /// Sin función todavía (decisión del autor). El documento lo pinta en blanco con fusión «Superponer» sobre la toma
    /// esmerilada; aquí el fondo es negro, así que usa el gris translúcido de los botones redondos.
    private var customizeButton: some View {
        let shape = Tokens.customizeButton
        let label = Tokens.customizeLabel
        let tint = DesignV2StyleSheet.Config.backButtonTint
        let size = DesignTextMetrics.fontSize(glyphHeight: label.frame.height, sample: "Personalizar", weight: .regular)
        return Button {} label: {
            Text("Personalizar")
                .font(.system(size: size * scale))
                .foregroundStyle(Color(designRGBA: label.color).opacity(label.opacity))
                .frame(width: shape.frame.width * scale, height: max(shape.frame.height * scale, CameraControl.minimumHitSize))
                .background {
                    shape.roundedRectangle(scale: scale)
                        .fill(Color(designRGBA: tint.color).opacity(tint.opacity))
                        .frame(height: shape.frame.height * scale)
                }
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Todavía no disponible"))
        .accessibilityIdentifier("camera.filterCustomize")
        .position(local(center: shape.frame))
    }

    /// Centro de un rectángulo de diseño, en puntos de vista relativos al panel.
    private func local(center rect: CGRect) -> CGPoint {
        CGPoint(x: (rect.midX - layout.frame.minX) * scale, y: (rect.midY - layout.frame.minY) * scale)
    }
}
