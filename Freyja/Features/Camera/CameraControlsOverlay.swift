import SwiftUI

/// Zonas táctiles sobre el lienzo renderizado. Cada una refleja su pulsación en el modelo; el render hace el resto.
struct CameraControlsOverlay: View {
    let model: CameraInteractionModel
    /// Puntos de vista por punto de diseño.
    let scale: CGFloat
    /// Alto del área segura superior del dispositivo (Dynamic Island, muesca), en puntos de vista: el lienzo la ignora.
    var safeAreaTop: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Altura propia del control segmentado, medida tras su primera colocación.
    @State private var captureModePickerHeight: CGFloat = 0
    /// Proporción recién elegida, cuyo nombre se ve un momento sobre la toma.
    @State private var announcedAspectRatio: AspectRatioOption?
    /// `onEnded` no llega si el sistema cancela el gesto (otra app, una llamada, un tercer dedo); el `GestureState` sí vuelve
    /// a reposo, y con él se cierra el gesto en el modelo. Sin esto, el siguiente pellizco partía de un zoom antiguo.
    @GestureState private var isPinching = false
    @GestureState private var isDraggingZoomDial = false
    /// Si el gesto de la hoja termina sin `onEnded` (cancelado), el modelo lo da por soltado.
    @GestureState private var isDraggingSheet = false
    /// Aviso de grabación sin sonido; guarda el número de aviso para que uno nuevo reinicie la cuenta.
    @State private var shownMicrophoneWarning: Int?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if model.isSettingsSheetShown {
                settingsSheetLayer
            } else if let option = model.shownParameterPanel {
                parameterPanelLayer(option)
            } else {
                cameraControlsLayer
            }
            if model.isCaptureSettingsShown {
                captureSettingsLayer
            }
            if model.isHistogramShown {
                HistogramPanel(model: model, scale: scale)
                    .position(position(of: DesignV2StyleSheet.Contextual.main1.frame))
                    .transition(.opacity)
            }
        }
        .animation(captureSettingsAnimation, value: model.isCaptureSettingsShown)
        .animation(.motion(CameraMotionTokens.optionToggle), value: model.isHistogramShown)
        .animation(filterStripAnimation, value: model.isFilterStripShown)
        .animation(parameterPanelAnimation, value: model.shownParameterPanel)
        .onChange(of: model.aspectRatio) { _, newValue in announcedAspectRatio = newValue }
        .onChange(of: model.microphoneWarning) { _, newValue in shownMicrophoneWarning = newValue }
        .task(id: shownMicrophoneWarning) {
            guard let shown = shownMicrophoneWarning else { return }
            try? await Task.sleep(for: CameraMotionTokens.microphoneWarningDuration)
            if shownMicrophoneWarning == shown { shownMicrophoneWarning = nil }
        }
        .task(id: announcedAspectRatio) {
            guard let shown = announcedAspectRatio else { return }
            try? await Task.sleep(for: CameraMotionTokens.aspectRatioLabelDuration)
            if announcedAspectRatio == shown { announcedAspectRatio = nil }
        }
        .onChange(of: isPinching) { _, pinching in if !pinching { model.pinchEnded() } }
        .sensoryFeedback(trigger: model.hapticCue) { _, cue in cue.map { Self.feedback(for: $0.token) } }
    }

    // MARK: - Pantalla de cámara

    private var cameraControlsLayer: some View {
        ZStack(alignment: .topLeading) {
            // Pellizcar en cualquier parte de la imagen cambia el zoom; los controles quedan por encima
            Color.clear
                .contentShape(Rectangle())
                .gesture(pinchToZoom)
                .accessibilityHidden(true)
            framingGrid
            zoomDialArea
            if let option = announcedAspectRatio {
                let frame = model.captureFrame
                AspectRatioLabel(option: option)
                    .frame(width: CameraStyleSheet.canvasSize.width * scale)
                    .padding(.top, AspectRatioLabel.top(captureFrameMinY: frame.minY, scale: scale, safeAreaTop: safeAreaTop))
                    .transition(.opacity)
            }
            // El selector de filtros ocupa la barra inferior: sus botones se quitan y la barra superior sigue
            ForEach(CameraControl.allCases.filter { $0 != .captureMode && (!model.isFilterStripShown || $0.isToggle) },
                    id: \.self) { control in
                controlButton(control)
            }
            if model.isFilterStripShown {
                filterPanel
            } else if let start = model.recordingStartDate {
                recordingTimer(since: start)
            } else {
                captureModePicker
            }
            if shownMicrophoneWarning != nil {
                microphoneWarning
                    .transition(.opacity)
            }
        }
    }

    private func controlButton(_ control: CameraControl) -> some View {
        Button { action(for: control) } label: {
            // La cara de detener se dibuja dentro del propio obturador: una capa aparte encima, aunque no recoja toques,
            // deja el centro del botón sin elemento de accesibilidad y las pruebas de interfaz tocan fuera de él
            ZStack {
                if control == .shutter, model.isRecording {
                    recordingStopFace
                }
                hitArea(size: control.hitFrame.size)
            }
        }
            .buttonStyle(PressReportingButtonStyle { isPressed in model.setPressed(isPressed, control: control) })
            .accessibilityLabel(accessibilityLabel(for: control))
            .accessibilityValue(accessibilityValue(for: control))
            .accessibilityAddTraits(control == .livePhoto ? .isToggle : [])
            .disabled(control == .filters && !model.areFiltersAvailable)
            .accessibilityIdentifier("camera.\(control.rawValue)")
            .position(position(of: control.hitFrame))
    }

    private func action(for control: CameraControl) {
        switch control {
        case .shutter: model.shutterReleased()
        case .settings: model.toggleSettingsSheet()
        case .cameraModes: model.isRecording ? model.toggleRecordingPause() : model.toggleCaptureSettings()
        case _ where control.isToggle: model.topBarButtonReleased(control)
        default: break
        }
    }

    /// Lo que VoiceOver lee tras la etiqueta de cada botón de la barra superior: la opción elegida.
    private func accessibilityValue(for control: CameraControl) -> Text {
        switch control {
        case .filters: Text(verbatim: model.effectiveFilter.displayName)
        case .grid: Text(verbatim: model.gridMode.displayName)
        case .aspectRatio: Text(verbatim: "\(model.aspectRatio.displayName), \(model.aspectRatio.ratioText)")
        case .flash: Text(verbatim: model.flashMode.displayName)
        case .livePhoto: model.isLivePhotoOn ? Text("Activado") : Text("Desactivado")
        case .cameraModes where model.isRecording: model.isRecordingPaused ? Text("Activado") : Text("Desactivado")
        default: Text(verbatim: "")
        }
    }

    // MARK: - Cuadrícula, proporción y filtros

    /// La cuadrícula ocupa la toma y la sigue cuando cambia la proporción.
    private var framingGrid: some View {
        let frame = model.captureFrame
        return FramingGridView(mode: model.gridMode)
            .frame(width: frame.width * scale, height: frame.height * scale)
            .position(position(of: frame))
            .animation(reduceMotion ? nil : .motion(CameraMotionTokens.aspectRatioChange), value: model.aspectRatio)
    }

    /// Selector de filtros del diseño v2, en el sitio de la barra inferior, como el panel de parámetro.
    private var filterPanel: some View {
        FilterPanel(model: model, scale: scale)
            .position(position(of: ParameterPanelLayout().frame))
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    private var filterStripAnimation: Animation {
        if reduceMotion { return .motion(CameraMotionTokens.captureSettingsCrossfade) }
        return .motion(model.isFilterStripShown ? CameraMotionTokens.filterStripAppear : CameraMotionTokens.filterStripDisappear)
    }

    private func accessibilityLabel(for control: CameraControl) -> String {
        if control == .flash, model.flashMode == .torch { return String(localized: "Linterna") }
        if control == .cameraModes, model.isRecording { return String(localized: "Pausar grabación") }
        guard control == .shutter, model.captureMode == .video else { return control.accessibilityLabel }
        return model.isRecording ? String(localized: "Detener grabación") : String(localized: "Grabar vídeo")
    }

    /// La parte visible de la rueda del zoom (diseño v2), del borde superior del círculo a la barra inferior: arrastrar a
    /// los lados la gira. Para VoiceOver es un control ajustable que salta de lente en lente.
    private var zoomDialArea: some View {
        let wheel = ZoomDialMetrics.wheelFrame
        let barTop = CameraShapes[.frostedBarBottom].bounds.minY
        let dome = CGRect(x: wheel.minX, y: wheel.minY, width: wheel.width, height: barTop - wheel.minY)
        let zoom = Double(model.zoomFactor)
        let value = "\(ZoomDialScale.factorText(zoom, showsTimes: true)), \(ZoomDialScale.focalText(model.lensLayout.focalLength(atZoom: zoom)))"
        return Color.clear
            .contentShape(Rectangle())
            .frame(width: dome.width * scale, height: max(dome.height * scale, CameraControl.minimumHitSize))
            .gesture(DragGesture(minimumDistance: 4)
                .updating($isDraggingZoomDial) { _, isDragging, _ in isDragging = true }
                .onChanged { drag in model.zoomDialDragChanged(translationX: drag.translation.width / scale) }
                .onEnded { _ in model.zoomDialDragEnded() })
            .simultaneousGesture(pinchToZoom)
            .onChange(of: isDraggingZoomDial) { _, isDragging in if !isDragging { model.zoomDialDragEnded() } }
            .accessibilityElement()
            .accessibilityLabel(Text("Zoom"))
            .accessibilityValue(Text(verbatim: value))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.stepZoomToLens(upward: true)
                case .decrement: model.stepZoomToLens(upward: false)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("camera.zoomDial")
            .position(position(of: dome))
    }

    private var pinchToZoom: some Gesture {
        MagnifyGesture()
            .updating($isPinching) { _, pinching, _ in pinching = true }
            .onChanged { value in model.pinchChanged(magnification: value.magnification) }
            .onEnded { _ in model.pinchEnded() }
    }

    /// El cristal de la píldora, que sigue en el render, hace de fondo del control segmentado. La altura del control es
    /// la suya propia: se mide y el hueco vertical que deja se repite a los lados, para que el margen sea igual en todo el contorno.
    private var captureModePicker: some View {
        let pill = CameraControl.captureMode.visualFrame
        let gap = max((pill.height * scale - captureModePickerHeight) / 2, 0)
        return Picker("Modo de captura", selection: Binding(get: { model.captureMode }, set: { model.setCaptureMode($0) })) {
            Text("Foto").tag(CaptureMode.photo)
            Text("Vídeo").tag(CaptureMode.video)
        }
        .pickerStyle(.segmented)
        .controlSize(.large)
        .labelsHidden()
        .environment(\.colorScheme, .dark)
        .disabled(model.isRecording)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { captureModePickerHeight = $0 }
        .frame(width: pill.width * scale - 2 * gap)
        .frame(minHeight: CameraControl.minimumHitSize)
        .position(position(of: pill))
        .accessibilityIdentifier("camera.\(CameraControl.captureMode.rawValue)")
    }

    /// Mientras se graba, el tiempo ocupa la píldora (diseño v2, Recording): un fondo negro translúcido y la cifra. Las pausas
    /// no cuentan: es lo que durará el vídeo.
    private func recordingTimer(since start: Date) -> some View {
        let background = DesignV2StyleSheet.Recording.timerBackground
        let label = DesignV2StyleSheet.Recording.timerLabel
        // El documento guarda la cifra como trazado: el cuerpo sale del alto de su tinta
        let fontSize = DesignTextMetrics.fontSize(glyphHeight: label.frame.height, sample: "00:00", weight: .regular)
        return TimelineView(.periodic(from: start, by: 1)) { context in
            let elapsed = Duration.seconds(model.recordingElapsed(at: context.date))
            let time = elapsed.formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
            Text(time)
                .font(.system(size: fontSize * scale))
                .monospacedDigit()
                .foregroundStyle(Color(designRGBA: label.color).opacity(label.opacity))
                .frame(width: background.frame.width * scale, height: background.frame.height * scale)
                .background(Color(designRGBA: background.color).opacity(background.opacity),
                            in: background.roundedRectangle(scale: scale))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.isRecordingPaused ? Text("Grabación en pausa") : Text("Grabando"))
                .accessibilityValue(Text(time))
        }
        .accessibilityIdentifier("camera.recordingIndicator")
        .position(position(of: background.frame))
    }

    /// Grabando, el botón de grabar pasa a detener: cara negra con un cuadrado rojo, dentro del aro del obturador.
    private var recordingStopFace: some View {
        let face = DesignV2StyleSheet.Recording.stopRing
        let symbol = DesignV2StyleSheet.Recording.stopSymbol
        return ZStack {
            Circle()
                .fill(Color(designRGBA: face.color).opacity(face.opacity))
                .frame(width: face.frame.width * scale, height: face.frame.height * scale)
            symbol.roundedRectangle(scale: scale)
                .fill(Color(designRGBA: symbol.color).opacity(symbol.opacity))
                .frame(width: symbol.frame.width * scale, height: symbol.frame.height * scale)
                .offset(x: (symbol.frame.midX - face.frame.midX) * scale, y: (symbol.frame.midY - face.frame.midY) * scale)
        }
        .offset(x: (face.frame.midX - CameraControl.shutter.hitFrame.midX) * scale,
                y: (face.frame.midY - CameraControl.shutter.hitFrame.midY) * scale)
        .accessibilityHidden(true)
        .transition(.opacity)
    }

    /// Encima del contador: el vídeo se está grabando, pero sin sonido. VoiceOver lo anuncia.
    private var microphoneWarning: some View {
        let barTop = CameraShapes[.frostedBarBottom].bounds.minY
        return Label {
            Text("Sin permiso de micrófono: el vídeo se grabará sin sonido")
        } icon: {
            Image(systemName: "mic.slash.fill")
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.black.opacity(0.6), in: Capsule())
        .accessibilityIdentifier("camera.microphoneWarning")
        .onAppear {
            AccessibilityNotification.Announcement(String(localized: "Sin permiso de micrófono: el vídeo se grabará sin sonido")).post()
        }
        .position(x: CameraStyleSheet.canvasSize.width / 2 * scale, y: (barTop - 90) * scale)
    }

    // MARK: - Ajustes de captura

    private var captureSettingsGeometry: CaptureSettingsLayout {
        CaptureSettingsLayout(anchor: CameraControl.cameraModes.visualFrame, canvasWidth: CameraStyleSheet.canvasSize.width,
                              margin: CameraMotionTokens.captureSettingsMargin, anchorGap: CameraMotionTokens.captureSettingsAnchorGap)
    }

    /// Dos vistas: la que recoge los toques de fuera y el popover, cada una con su transición.
    @ViewBuilder private var captureSettingsLayer: some View {
        let geometry = captureSettingsGeometry
        let canvas = CameraStyleSheet.canvasSize
        // `position` estira el popover a todo el lienzo: el ancla de la escala se da en fracciones del lienzo.
        // Crece desde la punta de la cola; con «Reducir movimiento», solo fundido
        let tip = UnitPoint(x: geometry.tailTip.x / canvas.width, y: geometry.tailTip.y / canvas.height)
        let transition: AnyTransition = reduceMotion
            ? .opacity
            : .scale(scale: CameraMotionTokens.captureSettingsInitialScale, anchor: tip).combined(with: .opacity)
        // Tocar fuera del popover lo cierra, como un popover del sistema
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { model.hideCaptureSettings() }
            .accessibilityHidden(true)
        CaptureSettingsPopover(model: model, layout: geometry, scale: scale)
            .position(position(of: geometry.frame))
            .transition(transition)
    }

    private var captureSettingsAnimation: Animation {
        if reduceMotion { return .motion(CameraMotionTokens.captureSettingsCrossfade) }
        return .motion(model.isCaptureSettingsShown ? CameraMotionTokens.captureSettingsAppear : CameraMotionTokens.captureSettingsDisappear)
    }

    // MARK: - Paneles de parámetro

    /// El panel tapa la barra inferior; tocar fuera de él (sobre la toma) lo cierra.
    @ViewBuilder private func parameterPanelLayer(_ option: SettingsSheetOption) -> some View {
        let frame = ParameterPanelLayout().frame
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { model.hideParameterPanel() }
            .accessibilityHidden(true)
        ParameterPanel(model: model, option: option, scale: scale)
            .id(option)
            .position(position(of: frame))
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    private var parameterPanelAnimation: Animation {
        if reduceMotion { return .motion(CameraMotionTokens.parameterPanelCrossfade) }
        return .motion(model.shownParameterPanel != nil ? CameraMotionTokens.parameterPanelAppear : CameraMotionTokens.parameterPanelDisappear)
    }

    // MARK: - Hoja de ajustes

    private var settingsSheetLayer: some View {
        let panel = CameraShapes[SettingsSheetStyleSheet.panel.shape].bounds
        return ZStack(alignment: .topLeading) {
            // Tocar fuera de la hoja la cierra, como cualquier hoja del sistema
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { model.hideSettingsSheet() }
                .accessibilityHidden(true)
            hitArea(size: panel.size)
                .gesture(sheetDrag)
                .position(position(of: panel))
                .accessibilityHidden(true)
            grabber
            ForEach(SettingsSheetOption.allCases, id: \.self) { option in
                optionButton(option.rawValue)
            }
            settingsScrollIndicator
            profilePicker(above: panel)
        }
        .onChange(of: isDraggingSheet) { _, isDragging in
            // En la siguiente vuelta: si el gesto terminó con normalidad, `onEnded` ya lo asentó con su inercia
            if !isDragging { DispatchQueue.main.async { model.sheetDragCancelled() } }
        }
        .accessibilityScrollAction { edge in
            // Pasar a la fila siguiente o volver a la anterior; las opciones fuera de la ventana siguen accesibles
            switch edge {
            case .bottom: model.scrollSettingsSheet(rows: 1)
            case .top: model.scrollSettingsSheet(rows: -1)
            default: break
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("camera.settingsSheet")
        .accessibilityAction(.escape) { model.hideSettingsSheet() }
    }

    /// Segmentado Photo · Cinema · Press sobre la hoja (diseño v2, Menu), a la misma distancia de su borde superior que en
    /// el documento.
    private func profilePicker(above panel: CGRect) -> some View {
        let tokens = DesignV2StyleSheet.Menu.self
        let gap = tokens.panel.frame.minY - tokens.segmentedTrack.frame.minY
        let track = tokens.segmentedTrack.frame
        let frame = CGRect(x: panel.midX - track.width / 2, y: panel.minY - gap, width: track.width, height: track.height)
        return DesignSegmentedControl(
            segments: CaptureProfile.allCases.map { profile in
                DesignSegmentedControl.Segment(id: profile.rawValue, title: profile.title, accessibilityLabel: profile.title,
                                               isSelected: profile == model.captureProfile)
            },
            track: tokens.segmentedTrack, selection: tokens.segmentedSelection,
            selectedLabel: tokens.segmentedFirstLabel, unselectedLabel: tokens.segmentedSecondLabel,
            scale: scale, identifierPrefix: "profile"
        ) { index in CaptureProfile(rawValue: index).map(model.selectCaptureProfile) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Perfil"))
        .position(position(of: frame))
        .transition(.opacity)
    }

    /// Solo mientras las opciones se desplazan: sigue al dedo sin animación y, al soltar, se asienta con la hoja. Aparecer
    /// y desaparecer son fundidos, así que no cambia con «Reducir movimiento» salvo el asentamiento, que es inmediato.
    @ViewBuilder private var settingsScrollIndicator: some View {
        if let frame = SettingsSheetLayout.scrollIndicator(optionCount: SettingsSheetOption.allCases.count,
                                                           scroll: model.settingsScrollOffset) {
            let isShown = model.isSettingsScrollIndicatorShown
            Capsule()
                .fill(.white.opacity(CameraMotionTokens.settingsScrollIndicatorOpacity))
                .frame(width: frame.width * scale, height: frame.height * scale)
                .position(position(of: frame))
                .animation(model.isSettingsScrollDragging || reduceMotion ? nil : .motion(CameraMotionTokens.sheetSettle),
                           value: model.settingsScrollOffset)
                .opacity(isShown ? 1 : 0)
                .animation(.motion(isShown ? CameraMotionTokens.settingsScrollIndicatorAppear
                                           : CameraMotionTokens.settingsScrollIndicatorDisappear), value: isShown)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var grabber: some View {
        let frame = CameraShapes[SettingsSheetStyleSheet.grabber.shape].bounds
        return hitArea(size: frame.size)
            .gesture(sheetDrag)
            .position(position(of: frame))
            .accessibilityElement()
            .accessibilityLabel(Text("Cerrar ajustes"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("camera.settingsGrabber")
            .accessibilityAction { model.hideSettingsSheet() }
    }

    /// En coordenadas de la pantalla: las opciones a las que va pegado el gesto se mueven con el propio desplazamiento, y
    /// en sus coordenadas locales la traslación del dedo se encogía y estiraba con cada fotograma (el temblor al
    /// desplazar o bajar la hoja con el dedo apoyado).
    private var sheetDrag: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .updating($isDraggingSheet) { _, isDragging, _ in isDragging = true }
            .onChanged { value in model.sheetDragChanged(translationY: value.translation.height / scale) }
            .onEnded { value in model.sheetDragEnded(predictedTranslationY: value.predictedEndTranslation.height / scale) }
    }

    private func optionButton(_ index: Int) -> some View {
        // El círculo y su texto forman un solo control; con la hoja desplazada, solo recoge toques dentro de la ventana
        let frame = SettingsSheetLayout.frame(of: index, scroll: model.settingsScrollOffset)
        let isInView = SettingsSheetLayout.viewport.contains(CGPoint(x: frame.midX, y: frame.midY))
        let sheetOption = SettingsSheetOption(rawValue: index)
        let isToggle = sheetOption?.isToggle ?? false
        let isOn = model.settingsOptionsOn[index]
        return Button { model.toggleOption(index) } label: { hitArea(size: frame.size) }
            .buttonStyle(PressReportingButtonStyle { isPressed in model.setOptionPressed(isPressed, index: index) })
            // Arrastrar sobre una opción también desplaza las filas o baja la hoja. Mientras el dedo arrastra, la opción
            // que sale de la ventana sigue recibiendo el gesto: si dejara de hacerlo, el sistema lo cancelaría a medias
            .simultaneousGesture(sheetDrag)
            .allowsHitTesting(isInView || isDraggingSheet)
            .position(position(of: frame))
            .accessibilityLabel(Text(verbatim: sheetOption?.title ?? ""))
            .accessibilityValue(isToggle ? (isOn ? Text("Activado") : Text("Desactivado")) : Text(verbatim: ""))
            .accessibilityAddTraits(isToggle ? .isToggle : .isButton)
            .accessibilityIdentifier("camera.settingsOption\(index)")
    }

    // MARK: - Utilidades

    private func hitArea(size designSize: CGSize) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .frame(width: max(designSize.width * scale, CameraControl.minimumHitSize),
                   height: max(designSize.height * scale, CameraControl.minimumHitSize))
    }

    private func position(of designFrame: CGRect) -> CGPoint {
        CGPoint(x: designFrame.midX * scale, y: designFrame.midY * scale)
    }

    private static func feedback(for token: HapticToken) -> SensoryFeedback {
        switch token {
        case .impact(let sharpness, let intensity):
            let flexibility: SensoryFeedback.Flexibility = sharpness < 0.34 ? .soft : (sharpness < 0.67 ? .solid : .rigid)
            return .impact(flexibility: flexibility, intensity: intensity)
        case .selection:
            return .selection
        }
    }
}

extension Color {
    /// Color sRGB de un token de diseño.
    init(designRGBA rgba: RGBA) {
        self.init(.sRGB, red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.alpha)
    }
}

private struct PressReportingButtonStyle: ButtonStyle {
    let onPressChange: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, isPressed in onPressChange(isPressed) }
    }
}
