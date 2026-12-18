import SwiftUI

/// Popover «Ajustes de captura» de Ajustes.pxd, que sale del botón izquierdo de la barra inferior. Lo dibuja SwiftUI
/// (menús y control deslizante del sistema) con la geometría, los grises y las opacidades del documento.
/// Formato, contenedor y compresión solo cambian lo que se ve: la captura todavía no los usa.
struct CaptureSettingsPopover: View {
    let model: CameraInteractionModel
    let layout: CaptureSettingsLayout
    /// Puntos de vista por punto de diseño.
    let scale: CGFloat

    private typealias Style = CaptureSettingsStyleSheet

    /// Puntos de vista por punto del documento.
    private var unit: CGFloat { scale * layout.documentScale }

    var body: some View {
        let frame = layout.frame
        ZStack(alignment: .topLeading) {
            halo
            balloon
            label(Text("Ajustes de captura"), style: Style.title)
                .accessibilityAddTraits(.isHeader)
            formatRow
            containerRow
            extraOptionRow
            compressionSection
        }
        .frame(width: frame.width * scale, height: frame.height * scale, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("camera.captureSettings")
        .accessibilityAction(.escape) { model.hideCaptureSettings() }
    }

    // MARK: - Globo

    private var balloonShape: CanvasPathShape {
        CanvasPathShape(path: layout.balloonPath, scale: scale)
    }

    private var balloon: some View {
        let token = Style.balloon
        let width = token.size.width * unit
        let frameHeight = layout.frame.height * scale
        // El degradado se centra en el globo, sin la cola; más allá de medio ancho se queda en el gris del borde
        let gradient = RadialGradient(colors: [Color(.sRGB, white: token.centerGray), Color(.sRGB, white: token.edgeGray)],
                                      center: UnitPoint(x: 0.5, y: token.size.height * unit / 2 / frameHeight),
                                      startRadius: 0, endRadius: width / 2)
        return balloonShape
            .fill(gradient)
            .opacity(token.fillOpacity)
            // Tocar el globo fuera de un control no lo cierra
            .contentShape(balloonShape)
            .onTapGesture {}
            .accessibilityHidden(true)
    }

    /// Solo por fuera del globo: dentro, el documento apenas lo oscurece y el globo ya deja ver el fondo.
    private var halo: some View {
        let token = Style.balloon
        let sigma = token.haloSigma * unit
        return balloonShape
            .fill(Color.black.opacity(token.haloOpacity))
            .blur(radius: sigma)
            .mask {
                Rectangle()
                    .padding(-3 * sigma)
                    .overlay { balloonShape.fill(.black).blendMode(.destinationOut) }
                    .compositingGroup()
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: - Filas

    private var formatRow: some View {
        let format = model.captureSettings.format
        return menuRow(Style.rows[0], title: Text("Formato"), value: format.displayName, identifier: "captureFormat") {
            Picker(selection: Binding(get: { model.captureSettings.format }, set: { model.setCaptureFormat($0) })) {
                ForEach(CaptureFileFormat.allCases, id: \.self) { Text(verbatim: $0.displayName).tag($0) }
            } label: {
                Text("Formato")
            }
        }
    }

    private var containerRow: some View {
        let container = model.captureSettings.container
        return menuRow(Style.rows[1], title: Text("Contenedor"), value: container.displayName, identifier: "captureContainer") {
            Picker(selection: Binding(get: { model.captureSettings.container }, set: { model.setCaptureContainer($0) })) {
                ForEach(CaptureContainer.allCases, id: \.self) { Text(verbatim: $0.displayName).tag($0) }
            } label: {
                Text("Contenedor")
            }
        }
    }

    /// Opción propia del formato elegido (diseño v2, Formats): solo aparece con los formatos que la necesitan. Hoy solo
    /// hay una por formato; con varias, el diseño prevé recorrerlas con un deslizador vertical (pendiente de diseño).
    private var extraOptionRow: some View {
        let options = model.captureSettings.format.extraOptions
        let value = options.first.map { String(localized: $0.title) } ?? String(localized: "Ninguna")
        return menuRow(Style.rows[2], title: Text("Opción extra"), value: value, identifier: "captureExtraOption") {
            if options.isEmpty {
                Button("Sin opciones para este formato") {}
                    .disabled(true)
            } else {
                ForEach(options, id: \.self) { option in
                    Button {} label: { Label { Text(option.title) } icon: { Image(systemName: "checkmark") } }
                }
            }
        }
        .animation(.motion(CameraMotionTokens.optionToggle), value: options)
    }

    /// Ubicación en los metadatos, apagada por omisión. Está lista (modelo, permiso y guardado), pero aún no se muestra:
    /// la fila extra del documento es para opciones de formato. Cuando tenga su sitio, basta con añadirla a `body`.
    private var locationRow: some View {
        let isOn = model.captureSettings.tagsLocation
        let value = isOn ? String(localized: "Sí") : String(localized: "No")
        return menuRow(Style.rows[2], title: Text("Ubicación"), value: value, identifier: "captureLocation") {
            Picker(selection: Binding(get: { model.captureSettings.tagsLocation }, set: { model.setLocationTagging($0) })) {
                Text("No").tag(false)
                Text("Sí").tag(true)
            } label: {
                Text("Ubicación")
            }
        }
    }

    /// Texto, valor y flecha del documento, con un menú del sistema que ocupa toda la fila.
    private func menuRow(_ row: CaptureSettingsRowToken, title: Text, value: String, identifier: String,
                         @ViewBuilder content: () -> some View) -> some View {
        let hitFrame = row.label.frame.union(row.value.frame).union(row.chevron)
        return ZStack(alignment: .topLeading) {
            label(title, style: row.label)
            label(Text(verbatim: value), style: row.value)
            Image(systemName: "chevron.down")
                .resizable()
                .scaledToFit()
                .fontWeight(CameraMotionTokens.captureSettingsChevronWeight.fontWeight)
                .foregroundStyle(Color(.sRGB, white: row.chevronGray))
                .frame(width: row.chevron.width * unit, height: row.chevron.height * unit)
                .position(x: row.chevron.midX * unit, y: row.chevron.midY * unit)
            Menu {
                content()
            } label: {
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: hitFrame.width * unit, height: max(hitFrame.height * unit, CameraControl.minimumHitSize))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(Text(verbatim: value))
            .accessibilityIdentifier("camera.\(identifier)")
            .position(x: hitFrame.midX * unit, y: hitFrame.midY * unit)
        }
    }

    // MARK: - Compresión

    private var compressionSection: some View {
        let slider = Style.compression
        let isEnabled = model.captureSettings.format.allowsCompression
        let percent = Text(model.captureSettings.compression, format: .percent.precision(.fractionLength(0)))
        return ZStack(alignment: .topLeading) {
            label(Text("Compresión"), style: slider.title)
                .accessibilityHidden(true)
            label(percent, style: slider.value)
                .accessibilityHidden(true)
            compressionSlider(slider, percent: percent)
        }
        .opacity(isEnabled ? 1 : slider.disabledOpacity)
        .disabled(!isEnabled)
        .animation(.motion(CameraMotionTokens.optionToggle), value: isEnabled)
    }

    private func compressionSlider(_ slider: CaptureSettingsSliderToken, percent: Text) -> some View {
        let value = model.captureSettings.compression
        let thumbX = slider.thumbCenterX(for: value)
        let track = slider.track
        let hitHeight = max(slider.thumbSize.height * unit, CameraControl.minimumHitSize)
        let ticks = slider.tickFractions.count
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: slider.trackCornerRadius * unit)
                .fill(Color(.sRGB, white: slider.trackGray))
                .frame(width: track.width * unit, height: track.height * unit)
                .position(x: track.midX * unit, y: track.midY * unit)
            RoundedRectangle(cornerRadius: slider.trackCornerRadius * unit)
                .fill(Color(.sRGB, white: slider.fillGray))
                .frame(width: (thumbX - track.minX) * unit, height: track.height * unit)
                .position(x: (track.minX + thumbX) / 2 * unit, y: track.midY * unit)
            ForEach(slider.tickFractions.indices, id: \.self) { index in
                Circle()
                    .fill(Color(.sRGB, white: slider.tickGray))
                    .opacity(slider.tickOpacity)
                    .frame(width: slider.tickDiameter * unit, height: slider.tickDiameter * unit)
                    .position(x: (track.minX + slider.tickFractions[index] * track.width) * unit, y: slider.tickCenterY * unit)
            }
            RoundedRectangle(cornerRadius: slider.thumbCornerRadius * unit)
                .fill(Color(.sRGB, white: slider.thumbGray))
                .frame(width: slider.thumbSize.width * unit, height: slider.thumbSize.height * unit)
                .position(x: thumbX * unit, y: track.midY * unit)
            Color.clear
                .contentShape(Rectangle())
                .frame(width: track.width * unit, height: hitHeight)
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    model.setCompression(slider.value(atDocumentX: track.minX + drag.location.x / unit))
                })
                .accessibilityElement()
                .accessibilityLabel(Text("Compresión"))
                .accessibilityValue(percent)
                .accessibilityAdjustableAction { direction in
                    // Un paso por marca del carril
                    let step = 1 / Double(max(ticks - 1, 1))
                    switch direction {
                    case .increment: model.setCompression(value + step)
                    case .decrement: model.setCompression(value - step)
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier("camera.captureCompression")
                .position(x: track.midX * unit, y: track.midY * unit)
        }
    }

    // MARK: - Utilidades

    private func label(_ text: Text, style: PopoverTextToken) -> some View {
        text
            .font(.system(size: style.size * unit, weight: style.weight.fontWeight))
            .tracking(style.tracking * unit)
            .foregroundStyle(Color(.sRGB, white: style.gray, opacity: style.opacity))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: style.frame.width * unit, height: style.frame.height * unit,
                   alignment: style.alignment == .leading ? .leading : .trailing)
            .position(x: style.frame.midX * unit, y: style.frame.midY * unit)
    }
}

/// Trazado en puntos de diseño dibujado en puntos de vista.
struct CanvasPathShape: Shape {
    let path: CGPath
    let scale: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(path).applying(CGAffineTransform(scaleX: scale, y: scale))
    }
}

extension GlyphWeight {
    var fontWeight: Font.Weight {
        switch self {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        }
    }
}

extension Animation {
    /// La misma curva que usa el render para sus valores animados.
    static func motion(_ curve: MotionCurve) -> Animation {
        .timingCurve(curve.x1, curve.y1, curve.x2, curve.y2, duration: curve.duration)
    }
}
