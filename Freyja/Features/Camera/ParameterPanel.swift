import SwiftUI
import UIKit

/// Panel de un parámetro de captura (obturación, balance de blancos, ISO, enfoque, tinte, compensación o apertura), con la
/// disposición del diseño v2 (`Configs.pxd`). Lo abre su opción de la hoja de ajustes y ocupa la barra inferior:
///
/// - arriba, «‹» vuelve a la hoja, el título en el centro y a la derecha el botón que fija el valor;
/// - en medio, la rueda de pulgar: marcas que se desplazan bajo una marca fija. Mientras se mueve, el título muestra el
///   valor; al soltar vuelve al título. Tocar el título deja el valor a la vista. Doble toque sobre la rueda: reinicia;
/// - abajo, dos botones redondos (una marca menos y una más) y el segmentado con los modos y las referencias del
///   parámetro. El segmentado no crece: enseña dos opciones y, si hay más, se desplaza para mostrar la siguiente.
///
/// Donde la toma invade la barra (proporciones altas) no hay negro: un velo tapa los controles de debajo y textos y marcas
/// llevan un halo negro. Por ahora los valores no cambian la captura.
struct ParameterPanel: View {
    let model: CameraInteractionModel
    let option: SettingsSheetOption
    /// Puntos de vista por punto de diseño.
    let scale: CGFloat
    var layout = ParameterPanelLayout()

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Marca elegida al empezar a arrastrar la rueda; mientras no es `nil`, el título enseña el valor.
    @State private var dragStartIndex: Int?
    /// Tocar el título deja el valor a la vista hasta volver a tocarlo.
    @State private var isValuePinnedInTitle = false

    private typealias Tokens = DesignV2StyleSheet.Config
    private var content: ParameterPanelContent { model.parameterPanelContent(option) }
    private var highlight: Color { Color(designRGBA: CameraMotionTokens.activeIconColor) }

    var body: some View {
        let content = content
        let frame = layout.frame
        ZStack(alignment: .topLeading) {
            background
            Group {
                roundButton(symbol: "chevron.left", color: .white, shape: Tokens.backButton,
                            label: Text("Volver a los ajustes"), identifier: "parameterBack") {
                    model.hideParameterPanel(returningToSettings: true)
                }
                title(content)
                roundButton(symbol: content.isLocked ? "pin.fill" : "pin", color: content.isLocked ? highlight : .white,
                            shape: Tokens.pinButton, label: Text("Fijar"), identifier: "parameterLock") {
                    model.toggleParameterLock(option)
                }
                .accessibilityValue(content.isLocked ? Text("Activado") : Text("Desactivado"))
                .accessibilityAddTraits(.isToggle)
                wheel(content)
                contextButtons(content)
                segmented(content)
            }
            .shadow(color: .black.opacity(CameraMotionTokens.parameterPanelHaloOpacity), radius: CameraMotionTokens.parameterPanelHaloRadius * scale)
        }
        .frame(width: frame.width * scale, height: frame.height * scale, alignment: .topLeading)
        .animation(reduceMotion ? nil : .motion(CameraMotionTokens.optionToggle), value: content)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: content.title))
        .accessibilityIdentifier("camera.parameterPanel")
        .accessibilityAction(.escape) { model.hideParameterPanel() }
    }

    // MARK: - Fondo

    private var background: some View {
        BottomPanelBackground(model: model, frame: layout.frame, scale: scale)
    }

    // MARK: - Título

    /// El título, o el valor mientras se mueve la rueda o si se tocó el título.
    private func title(_ content: ParameterPanelContent) -> some View {
        let glyph = Tokens.title
        let showsValue = dragStartIndex != nil || isValuePinnedInTitle
        let text = showsValue ? content.valueText : content.title
        return Button { isValuePinnedInTitle.toggle() } label: {
            Text(verbatim: text)
                .font(.system(size: DesignTextMetrics.fontSize(glyphHeight: glyph.frame.height, sample: "Config", weight: .medium) * scale,
                              weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Color(designRGBA: glyph.color).opacity(glyph.opacity))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(reduceMotion ? .opacity : .numericText())
                .frame(width: titleWidth * scale, height: max(Tokens.backButton.frame.height * scale, CameraControl.minimumHitSize))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: content.title))
        .accessibilityValue(Text(verbatim: content.spokenValue))
        .accessibilityHint(Text("Muestra el valor en lugar del título"))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("camera.parameterTitle")
        .position(local(center: CGRect(x: glyph.frame.midX - titleWidth / 2, y: Tokens.backButton.frame.minY,
                                       width: titleWidth, height: Tokens.backButton.frame.height)))
    }

    /// Entre los dos botones de arriba, con su mismo margen.
    private var titleWidth: CGFloat {
        let margin = Tokens.backButton.frame.minX
        return Tokens.pinButton.frame.minX - Tokens.backButton.frame.maxX - 2 * margin
    }

    // MARK: - Rueda de pulgar

    /// Las marcas se desplazan bajo la marca fija del centro: la elegida está siempre debajo de ella. Una marca por paso
    /// de la escala, con la separación del documento; se apagan hacia los lados.
    private func wheel(_ content: ParameterPanelContent) -> some View {
        let ticks = Tokens.wheelTicks
        let center = Tokens.wheelCenter.frame
        let spacing = ticks.spacing
        let span = (ticks.centersX.last ?? center.midX) - (ticks.centersX.first ?? center.midX) + spacing
        let rect = CGRect(x: center.midX - span / 2, y: center.minY, width: span, height: center.height)
        let halfVisible = span / 2 / spacing
        let selected = content.selectedIndex
        let isActive = content.isScaleInEffect && !content.isLocked
        return ZStack {
            ForEach(0..<content.scaleCount, id: \.self) { index in
                let offset = CGFloat(index - selected)
                let distance = min(abs(offset) / max(halfVisible, 1), 1)
                Rectangle()
                    .fill(Color(designRGBA: ticks.strokeColor))
                    .frame(width: ticks.strokeWidth * scale, height: ticks.height * scale)
                    .opacity(abs(offset) > halfVisible || offset == 0 ? 0 : 1 - (1 - CameraMotionTokens.parameterPanelFarTickOpacity) * distance)
                    .offset(x: offset * spacing * scale)
            }
            // La marca fija: amarilla cuando el valor de la rueda es el que manda (modo manual)
            Rectangle()
                .fill(content.isScaleInEffect ? highlight : Color(designRGBA: Tokens.wheelCenter.color))
                .frame(width: ticks.strokeWidth * scale, height: center.height * scale)
        }
        .frame(width: rect.width * scale, height: rect.height * scale)
        .clipped()
        .opacity(isActive ? 1 : CameraMotionTokens.parameterPanelInactiveOpacity)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.resetParameter(option) }
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { drag in
                let start = dragStartIndex ?? selected
                dragStartIndex = start
                // Arrastrar a la izquierda trae las marcas de la derecha, como girar un anillo
                let steps = Int((-drag.translation.width / (spacing * scale)).rounded())
                model.setParameterIndex(start + steps, for: option)
            }
            .onEnded { _ in dragStartIndex = nil })
        .allowsHitTesting(!content.isLocked)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: content.scaleAccessibilityLabel))
        .accessibilityValue(Text(verbatim: content.spokenValue))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.stepParameter(option, by: 1)
            case .decrement: model.stepParameter(option, by: -1)
            @unknown default: break
            }
        }
        .accessibilityAction(named: Text("Restablecer")) { model.resetParameter(option) }
        .accessibilityIdentifier("camera.parameterScale")
        .position(local(center: rect))
    }

    /// Huecos modulares para las funciones propias del parámetro (no son «−» y «+»): cada parámetro declara cero, una o
    /// dos acciones, y un hueco sin acción no se dibuja.
    @ViewBuilder private func contextButtons(_ content: ParameterPanelContent) -> some View {
        let slots = [Tokens.leadingButton, Tokens.trailingButton]
        ForEach(Array(content.contextActions.prefix(ParameterContextAction.slotCount).enumerated()), id: \.element.id) { index, action in
            roundButton(symbol: action.symbol, color: action.isOn ? highlight : .white, shape: slots[index],
                        label: Text(verbatim: action.title), identifier: "parameterAction\(index)") {
                model.performParameterContextAction(action.id, for: option)
            }
            .accessibilityValue(action.isOn ? Text("Activado") : Text("Desactivado"))
            .disabled(content.isLocked)
            .opacity(content.isLocked ? CameraMotionTokens.parameterPanelInactiveOpacity : 1)
        }
    }

    // MARK: - Segmentado

    /// Dos huecos con las opciones del parámetro (modos y referencias). Con más de dos, la ventana empieza en la elegida y
    /// enseña la siguiente; deslizar lo desplaza una opción.
    private func segmented(_ content: ParameterPanelContent) -> some View {
        let chips = content.chips
        let windowStart = ParameterSegmentedWindow.start(selectedIndex: chips.firstIndex(where: \.isSelected), count: chips.count)
        let visible = chips.indices.filter { $0 >= windowStart && $0 < windowStart + 2 }
        return DesignSegmentedControl(
            segments: visible.map { DesignSegmentedControl.Segment(id: $0, title: chips[$0].text,
                                                                   accessibilityLabel: chips[$0].accessibilityLabel,
                                                                   isSelected: chips[$0].isSelected) },
            track: Tokens.segmentedTrack, selection: Tokens.segmentedSelection,
            selectedLabel: Tokens.segmentedFirstLabel, unselectedLabel: Tokens.segmentedSecondLabel,
            scale: scale, identifierPrefix: "parameterChip"
        ) { index in model.selectParameterChip(chips[index].action, for: option) }
        .gesture(DragGesture(minimumDistance: 12).onEnded { drag in
            // Deslizar a la izquierda trae la opción siguiente; a la derecha, la anterior
            let target = windowStart + (drag.translation.width < 0 ? 2 : -1)
            guard chips.count > 2, chips.indices.contains(target) else { return }
            model.selectParameterChip(chips[target].action, for: option)
        })
        .disabled(content.isLocked)
        .opacity(content.isLocked ? CameraMotionTokens.parameterPanelInactiveOpacity : 1)
        .position(local(center: Tokens.segmentedTrack.frame))
    }

    // MARK: - Utilidades

    /// Botón de cristal redondo del diseño v2: círculo blanco translúcido y su símbolo.
    private func roundButton(symbol: String, color: Color, shape: DesignV2Shape, label: Text, identifier: String,
                             action: @escaping () -> Void) -> some View {
        let tint = Tokens.backButtonTint
        let frame = shape.frame
        return Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color(designRGBA: tint.color).opacity(tint.opacity))
                    .frame(width: frame.width * scale, height: frame.height * scale)
                Image(systemName: symbol)
                    .font(.system(size: Tokens.backGlyph.frame.height * scale, weight: .semibold))
                    .foregroundStyle(color)
            }
            .frame(width: max(frame.width * scale, CameraControl.minimumHitSize),
                   height: max(frame.height * scale, CameraControl.minimumHitSize))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("camera.\(identifier)")
        .position(local(center: frame))
    }

    /// Centro de un rectángulo de diseño, en puntos de vista relativos al panel.
    private func local(center rect: CGRect) -> CGPoint {
        CGPoint(x: (rect.midX - layout.frame.minX) * scale, y: (rect.midY - layout.frame.minY) * scale)
    }
}

/// Qué dos opciones enseña el segmentado del panel: la elegida y la siguiente; al final, las dos últimas.
nonisolated enum ParameterSegmentedWindow {
    static func start(selectedIndex: Int?, count: Int) -> Int {
        guard count > 2 else { return 0 }
        return min(max(selectedIndex ?? 0, 0), count - 2)
    }
}

/// Tamaño de letra a partir de un texto que el documento guarda como trazado: el alto de su tinta.
enum DesignTextMetrics {
    private static var cache: [String: CGFloat] = [:]

    /// Cuerpo con el que `sample`, en la fuente del sistema, mide `glyphHeight` de tinta.
    static func fontSize(glyphHeight: CGFloat, sample: String, weight: UIFont.Weight) -> CGFloat {
        let key = "\(sample)|\(weight.rawValue)"
        let inkPerPoint = cache[key] ?? {
            let reference: CGFloat = 100
            let attributed = NSAttributedString(string: sample, attributes: [.font: UIFont.systemFont(ofSize: reference, weight: weight)])
            let ink = attributed.boundingRect(with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
                                              options: [.usesDeviceMetrics, .usesLineFragmentOrigin], context: nil)
            let value = ink.height / reference
            cache[key] = value
            return value
        }()
        return glyphHeight / max(inkPerPoint, 0.01)
    }
}

/// Fondo de los paneles que ocupan la barra inferior (parámetro, filtros): negro donde la cámara ya tiene su fondo negro
/// y velo negro donde la toma entra en el panel. Recoge los toques: tocar el panel fuera de un control no lo cierra.
struct BottomPanelBackground: View {
    let model: CameraInteractionModel
    let frame: CGRect
    let scale: CGFloat

    var body: some View {
        let photo = model.captureFrame.intersection(frame)
        let local = { (rect: CGRect) in
            CGRect(x: (rect.minX - frame.minX) * scale, y: (rect.minY - frame.minY) * scale,
                   width: rect.width * scale, height: rect.height * scale)
        }
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.black.opacity(CameraMotionTokens.parameterPanelVeilOpacity))
            Path { path in
                path.addRect(local(frame))
                if !photo.isNull { path.addRect(local(photo)) }
            }
            .fill(.black, style: FillStyle(eoFill: true))
        }
        .contentShape(Rectangle())
        .onTapGesture {}
        .accessibilityHidden(true)
    }
}
