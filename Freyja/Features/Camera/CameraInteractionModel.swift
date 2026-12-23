import Foundation
import Observation
import QuartzCore

/// Respuesta háptica pendiente. `sequence` cambia en cada una para que dos iguales seguidas también suenen.
struct HapticCue: Equatable {
    let token: HapticToken
    let sequence: Int
}

/// Estado de interacción de la pantalla de cámara. Los gestos cambian destinos; el render consulta el valor animado de cada fotograma.
/// El obturador, el selector Foto/Vídeo, el pellizco y las opciones de la barra superior se transmiten a `capture`.
@Observable
final class CameraInteractionModel: CameraSceneStateProvider {
    /// Claves de las opciones que se recuerdan entre sesiones: la primera vez valen lo de omisión.
    enum PreferenceKey {
        static let gridMode = "FreyjaGridMode"
        static let livePhoto = "FreyjaLivePhoto"
    }

    // Opciones de la barra superior, de izquierda a derecha
    private(set) var filter = CameraFilter.original
    private(set) var isFilterStripShown = false
    private(set) var gridMode: GridMode
    private(set) var aspectRatio = AspectRatioOption.film35
    private(set) var flashMode = FlashMode.off
    private(set) var isLivePhotoOn: Bool
    private(set) var captureMode = CaptureMode.photo
    /// Inicio de la grabación en curso, para el contador; `nil` si no se está grabando.
    private(set) var recordingStartDate: Date?
    /// Inicio de la pausa en curso; `nil` si se está grabando o no hay grabación.
    private(set) var recordingPauseDate: Date?
    /// Tiempo que la grabación en curso lleva en pausa, sin contar la pausa abierta.
    private(set) var recordingPausedDuration: TimeInterval = 0
    /// Zoom en factores del gran angular (1 = 24 mm), entre los límites de `lensLayout`.
    private(set) var zoomFactor: CGFloat = 1
    /// Lentes del teléfono; la cámara real informa de las suyas al conectarse.
    private(set) var lensLayout = LensLayout.fallback
    /// Destino de la escala del zoom: aparece al pellizcar o arrastrar sobre la cúpula y se va al poco de soltar.
    private(set) var isZoomDialShown = false
    /// Giro horario, en grados, que deja derechos los iconos con el teléfono como está: 0 = vertical,
    /// 90 = horizontal girado a la izquierda, −90 = horizontal girado a la derecha.
    private(set) var deviceRotationDegrees = 0.0
    /// Destino de la hoja de ajustes: con ella abierta, la superposición solo atiende a la hoja.
    private(set) var isSettingsSheetShown = false
    /// Por opción, en orden de lectura (`SettingsSheetOption`). Solo cuenta en los interruptores (macro y nivel), que
    /// empiezan apagados.
    private(set) var settingsOptionsOn = SettingsSheetOption.allCases.map(\.isOnByDefault)
    /// Hasta dónde llega el desplazamiento de las opciones de la hoja (para colocar sus botones), en puntos de diseño.
    private(set) var settingsScrollOffset: CGFloat = 0
    /// El indicador de desplazamiento de la hoja: solo se ve mientras las opciones se desplazan y un momento después.
    private(set) var isSettingsScrollIndicatorShown = false
    /// El dedo mueve las opciones: el indicador lo sigue sin animación.
    private(set) var isSettingsScrollDragging = false
    /// Popover «Ajustes de captura», que abre el botón izquierdo de la barra inferior.
    private(set) var isCaptureSettingsShown = false
    private(set) var captureSettings = CaptureSettings()
    /// Panel de parámetro abierto (obturación, balance de blancos…), que ocupa la barra inferior; `nil` si no hay ninguno.
    private(set) var shownParameterPanel: SettingsSheetOption?
    /// Fijado, el histograma sigue a la vista aunque se cierre el panel que lo trajo.
    private(set) var isHistogramPinned = false
    /// Último histograma de la vista previa; lo mide la vista Metal mientras algún panel lo muestra.
    private(set) var histogram = Histogram.empty
    private(set) var parameters = ParameterPanels()
    /// Perfil elegido en el segmentado de la hoja; los demás guardan sus ajustes en `savedProfiles`.
    private(set) var captureProfile = CaptureProfile.photo
    private(set) var hapticCue: HapticCue?
    /// Cambia cada vez que empieza una grabación sin permiso de micrófono: la pantalla avisa de que no habrá sonido.
    private(set) var microphoneWarning = 0

    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored var clock: () -> TimeInterval = { CACurrentMediaTime() }
    /// Cámara real; `nil` con la foto de referencia (simulador, pruebas de interfaz), donde los controles solo cambian de estado.
    @ObservationIgnored var capture: MediaCapturing? {
        // Una cámara recién conectada recibe lo que ya está elegido
        didSet { sendOptionsToCapture() }
    }
    @ObservationIgnored private let preferences: UserDefaults
    @ObservationIgnored private var frameChange = AnimatedValue(1)
    @ObservationIgnored private var frameChangeStart = CaptureFrameGeometry.documentFrame
    @ObservationIgnored private var recordButtonAmount = AnimatedValue(0)
    @ObservationIgnored private var sheetGrowth = AnimatedValue(0)
    @ObservationIgnored private var savedProfiles: [CaptureProfile: CaptureProfileSettings] = [:]
    @ObservationIgnored private var pressAmounts: [CameraControl: AnimatedValue] = [:]
    @ObservationIgnored private var iconActiveAmounts: [CameraControl: AnimatedValue] = [:]
    @ObservationIgnored private var iconRotation = AnimatedValue(-CameraMotionTokens.documentIconRotationDegrees)
    @ObservationIgnored private var iconOpacity = AnimatedValue(1)
    @ObservationIgnored private var iconFadeTask: Task<Void, Never>?
    @ObservationIgnored private var pinchStartZoom: CGFloat?
    @ObservationIgnored private var dialDragStartZoom: Double?
    /// Un pellizco que empieza durante un arrastre de la cúpula lo anula hasta que se suelta: si los dos movieran el zoom a
    /// la vez, cada uno desde su propio punto de partida, el zoom saltaría entre ambos.
    @ObservationIgnored private var isDialDragInterruptedByPinch = false
    @ObservationIgnored private var dialPresentation = AnimatedValue(0)
    @ObservationIgnored private var dialOpacity = AnimatedValue(0)
    @ObservationIgnored private var dialHideTask: Task<Void, Never>?
    @ObservationIgnored private var sheetPresentation = AnimatedValue(1)
    @ObservationIgnored private var sheetOpacity = AnimatedValue(1)
    @ObservationIgnored private var optionPressAmounts: [Int: AnimatedValue] = [:]
    @ObservationIgnored private var optionOnAmounts: [Int: AnimatedValue] = [:]
    @ObservationIgnored private var optionHighlightAmounts: [Int: AnimatedValue] = [:]
    /// Glifo y nombre traducido de cada opción para los interruptores de `settingsOptionsOn`: solo cambian al encender o
    /// apagar una, así que no se traducen ni pasan a mayúsculas en cada fotograma.
    @ObservationIgnored private var optionContentsCache: (optionsOn: [Bool], contents: [Int: SettingsOptionContent])?
    @ObservationIgnored private var sheetDragStartPresentation: Double?
    /// Desplazamiento de las opciones de la hoja en puntos de diseño, animado para el render.
    @ObservationIgnored private var settingsScroll = AnimatedValue(0)
    /// Al empezar a desplazar las opciones, su desplazamiento de partida; `nil` si el arrastre mueve la hoja entera.
    @ObservationIgnored private var settingsScrollDragStart: CGFloat?
    /// Traslación del gesto en el momento en que pasó de desplazar las opciones a bajar la hoja: la hoja cuenta desde ahí.
    @ObservationIgnored private var sheetDragTranslationOrigin: CGFloat = 0
    /// Última traslación del gesto, por si el sistema lo cancela sin terminarlo.
    @ObservationIgnored private var lastSheetDragTranslation: CGFloat = 0
    @ObservationIgnored private var settingsScrollIndicatorHideTask: Task<Void, Never>?
    @ObservationIgnored private var isSheetDismissArmed = false
    @ObservationIgnored private var hapticSequence = 0

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        gridMode = preferences.string(forKey: PreferenceKey.gridMode).flatMap(GridMode.init(rawValue:)) ?? .none
        isLivePhotoOn = preferences.object(forKey: PreferenceKey.livePhoto) as? Bool ?? true
    }

    // MARK: - Controles

    func setPressed(_ isPressed: Bool, control: CameraControl) {
        let now = clock()
        var value = pressAmounts[control] ?? AnimatedValue(0)
        // Los gestos de arrastre lo repiten en cada cambio: solo cuenta el primero
        guard value.target != (isPressed ? 1 : 0) else { return }
        value.animate(to: isPressed ? 1 : 0, at: now, motion: isPressed ? CameraMotionTokens.pressIn : CameraMotionTokens.pressOut)
        pressAmounts[control] = value
        // El obturador responde al disparar (al soltar), no al tocar
        if isPressed && control != .shutter { emitHaptic(CameraMotionTokens.touchDownHaptic) }
    }

    /// Pulsación completa del obturador: en modo foto hace una; en modo vídeo empieza o termina la grabación.
    func shutterReleased() {
        emitHaptic(CameraMotionTokens.shutterHaptic)
        switch captureMode {
        case .photo:
            capture?.capturePhoto(rotationAngle: captureRotationAngle)
        case .video:
            if isRecording {
                endRecording()
            } else {
                recordingStartDate = Date()
                // El micrófono no es imprescindible: se graba igual, pero sin sonido y avisando
                if let capture, !capture.canRecordAudio { microphoneWarning += 1 }
                capture?.startRecording(rotationAngle: captureRotationAngle)
            }
        }
    }

    // MARK: - Barra superior

    /// Pulsación completa de un botón de la barra superior. Filtros abre o cierra su tira; el resto pasa a su siguiente
    /// opción y, tras la última, vuelve a la primera.
    func topBarButtonReleased(_ control: CameraControl) {
        switch control {
        case .filters:
            guard areFiltersAvailable else { return }
            isFilterStripShown.toggle()
            if isFilterStripShown {
                isCaptureSettingsShown = false
                shownParameterPanel = nil
            }
        case .grid:
            gridMode = gridMode.next
            preferences.set(gridMode.rawValue, forKey: PreferenceKey.gridMode)
        case .aspectRatio:
            setAspectRatio(aspectRatio.next)
        case .flash:
            flashMode = flashMode.next
            capture?.setFlashMode(flashMode)
        case .livePhoto:
            isLivePhotoOn.toggle()
            preferences.set(isLivePhotoOn, forKey: PreferenceKey.livePhoto)
            capture?.setLivePhotoEnabled(isLivePhotoOn)
        default:
            return
        }
        updateHighlights()
    }

    func selectFilter(_ newFilter: CameraFilter) {
        guard areFiltersAvailable, newFilter != filter else { return }
        filter = newFilter
        emitHaptic(CameraMotionTokens.captureSettingChangeHaptic)
        sendLookToCapture()
        updateHighlights()
    }

    func hideFilterStrip() {
        isFilterStripShown = false
    }

    /// Los filtros no se aplican a RAW ni a sus derivados: con ese formato el botón se apaga y no se filtra nada.
    var areFiltersAvailable: Bool { captureSettings.format != .raw }

    /// El filtro que de verdad se aplica.
    var effectiveFilter: CameraFilter { areFiltersAvailable ? filter : .original }

    /// Toma de la proporción elegida, en puntos de diseño (destino de la animación).
    var captureFrame: CGRect { CaptureFrameGeometry.frame(longToShort: aspectRatio.longToShort) }

    /// Si el control está fuera de su opción por omisión: entonces se enciende (Live Photo nunca se colorea).
    func isHighlighted(_ control: CameraControl) -> Bool {
        switch control {
        case .filters: !effectiveFilter.isDefault
        case .grid: !gridMode.isDefault
        case .aspectRatio: !aspectRatio.isDefault
        case .flash: !flashMode.isDefault
        case .cameraModes: isRecordingPaused
        default: false
        }
    }

    /// Símbolo de la app para cada icono según su opción.
    func symbolName(of control: CameraControl) -> String? {
        switch control {
        case .filters: TopBarSymbols.filters
        case .grid: gridMode.symbolName
        case .aspectRatio: TopBarSymbols.aspectRatio
        case .flash: flashMode.symbolName
        case .livePhoto: isLivePhotoOn ? TopBarSymbols.livePhotoOn : TopBarSymbols.livePhotoOff
        case .cameraModes: isRecording ? TopBarSymbols.pauseRecording : TopBarSymbols.captureSettings
        default: nil
        }
    }

    private func setAspectRatio(_ option: AspectRatioOption) {
        let now = clock()
        frameChangeStart = currentCaptureFrame(at: now)
        aspectRatio = option
        if reduceMotion {
            frameChange.jump(to: 1)
        } else {
            frameChange.jump(to: 0)
            frameChange.animate(to: 1, at: now, motion: CameraMotionTokens.aspectRatioChange)
        }
        sendLookToCapture()
    }

    private func currentCaptureFrame(at time: TimeInterval) -> CGRect {
        CaptureFrameGeometry.transition(from: frameChangeStart, to: captureFrame, fraction: frameChange.value(at: time))
    }

    /// Anima el color de cada icono hacia su estado: encendido fuera de la opción por omisión.
    private func updateHighlights() {
        let now = clock()
        // El botón de ajustes de captura hace de pausa mientras se graba: se enciende como un interruptor
        for control in CameraControl.allCases where control.isToggle || control == .cameraModes {
            let target = isHighlighted(control) ? 1.0 : 0.0
            var value = iconActiveAmounts[control] ?? AnimatedValue(0)
            guard value.target != target else { continue }
            value.animate(to: target, at: now, motion: CameraMotionTokens.iconToggle)
            iconActiveAmounts[control] = value
        }
    }

    private func sendLookToCapture() {
        capture?.setOutputLook(OutputLook(filter: effectiveFilter, longToShort: aspectRatio.longToShort))
    }

    private func sendOptionsToCapture() {
        capture?.setFlashMode(flashMode)
        capture?.setLivePhotoEnabled(isLivePhotoOn)
        sendLookToCapture()
    }

    // MARK: - Captura

    var isRecording: Bool { recordingStartDate != nil }

    func setCaptureMode(_ mode: CaptureMode) {
        // Cambiar de modo a mitad de grabación dejaría el vídeo sin cerrar
        guard mode != captureMode, !isRecording else { return }
        captureMode = mode
        capture?.setCaptureMode(mode)
        // Bulb es una exposición larga de foto: en vídeo no existe y se vuelve a Auto
        parameters.captureModeChanged(to: mode)
        // El botón de grabar sustituye al obturador con un fundido, también con «Reducir movimiento»: no se mueve nada
        recordButtonAmount.animate(to: mode == .video ? 1 : 0, at: clock(), motion: CameraMotionTokens.recordButtonCrossfade)
        emitHaptic(CameraMotionTokens.captureModeHaptic)
    }

    // MARK: - Zoom

    /// `magnification` es la escala acumulada del pellizco desde que empezó.
    func pinchChanged(magnification: CGFloat) {
        if dialDragStartZoom != nil {
            dialDragStartZoom = nil
            isDialDragInterruptedByPinch = true
        }
        let start = pinchStartZoom ?? zoomFactor
        pinchStartZoom = start
        showZoomDial()
        setZoom(Double(start * magnification))
    }

    /// También al cancelarse el gesto (lo llama la vista cuando su `GestureState` vuelve a reposo): puede llegar dos veces.
    func pinchEnded() {
        pinchStartZoom = nil
        scheduleZoomDialHide()
    }

    /// Arrastre horizontal sobre la cúpula, en puntos de diseño desde que empezó: la escala sigue al dedo.
    func zoomDialDragChanged(translationX: CGFloat) {
        guard pinchStartZoom == nil, !isDialDragInterruptedByPinch else { return }
        let start = dialDragStartZoom ?? Double(zoomFactor)
        dialDragStartZoom = start
        showZoomDial()
        let degrees = Double(translationX) / ZoomDialMetrics.dragRadius * 180 / .pi
        setZoom(ZoomDialScale.zoom(from: start, turnedRightBy: degrees))
    }

    /// Al soltar cerca de una lente, la escala se asienta en ella. También al cancelarse el gesto: puede llegar dos veces.
    func zoomDialDragEnded() {
        let wasDragging = dialDragStartZoom != nil
        dialDragStartZoom = nil
        isDialDragInterruptedByPinch = false
        guard wasDragging else {
            scheduleZoomDialHide()
            return
        }
        let current = Double(zoomFactor)
        if let stop = lensLayout.stops.min(by: { abs(ZoomDialScale.angle(ofZoom: $0.zoom, currentZoom: current))
                                                  < abs(ZoomDialScale.angle(ofZoom: $1.zoom, currentZoom: current)) }),
           abs(ZoomDialScale.angle(ofZoom: stop.zoom, currentZoom: current)) <= CameraMotionTokens.zoomDialSnapDegrees {
            setZoom(stop.zoom)
        }
        scheduleZoomDialHide()
    }

    /// VoiceOver: subir o bajar lleva a la lente siguiente o a la anterior (o al límite, si no quedan).
    func stepZoomToLens(upward: Bool) {
        let current = Double(zoomFactor)
        let stops = lensLayout.stops.map(\.zoom) + [lensLayout.minimumZoom, lensLayout.maximumZoom]
        let next = upward ? stops.filter { $0 > current + 0.001 }.min() : stops.filter { $0 < current - 0.001 }.max()
        guard let next else { return }
        showZoomDial()
        setZoom(next)
        scheduleZoomDialHide()
    }

    /// La cámara informa de sus lentes; el zoom actual se ajusta a los nuevos límites.
    func setLensLayout(_ layout: LensLayout) {
        guard layout != lensLayout else { return }
        lensLayout = layout
        setZoom(Double(zoomFactor))
    }

    private func setZoom(_ requested: Double) {
        let zoom = min(max(requested, lensLayout.minimumZoom), lensLayout.maximumZoom)
        let previous = Double(zoomFactor)
        guard abs(zoom - previous) > 1e-9 else { return }
        // Al pasar por una lente (o llegar a ella) suena un toque, como un tope
        let crossesLens = lensLayout.stops.contains { stop in
            (previous < stop.zoom - 1e-6 && zoom >= stop.zoom - 1e-6) || (previous > stop.zoom + 1e-6 && zoom <= stop.zoom + 1e-6)
        }
        zoomFactor = CGFloat(zoom)
        capture?.setZoomFactor(CGFloat(zoom))
        if crossesLens { emitHaptic(CameraMotionTokens.lensStopHaptic) }
    }

    private func showZoomDial() {
        dialHideTask?.cancel()
        dialHideTask = nil
        guard !isZoomDialShown else { return }
        isZoomDialShown = true
        animateZoomDial(to: 1)
    }

    private func scheduleZoomDialHide() {
        dialHideTask?.cancel()
        dialHideTask = Task { [weak self] in
            try? await Task.sleep(for: CameraMotionTokens.dialIdleDelay)
            guard !Task.isCancelled, let self else { return }
            hideZoomDial()
        }
    }

    func hideZoomDial() {
        dialHideTask?.cancel()
        dialHideTask = nil
        guard isZoomDialShown, pinchStartZoom == nil, dialDragStartZoom == nil else { return }
        isZoomDialShown = false
        animateZoomDial(to: 0)
    }

    /// Sube desde la barra inferior y vuelve a ella; con «Reducir movimiento», solo un fundido en su sitio.
    private func animateZoomDial(to target: Double) {
        let now = clock()
        if reduceMotion {
            if dialPresentation.value(at: now) < 0.0001 { dialOpacity.jump(to: 0) }
            dialPresentation.jump(to: 1)
            dialOpacity.animate(to: target, at: now, motion: CameraMotionTokens.dialCrossfade)
        } else {
            if dialOpacity.value(at: now) < 0.0001 { dialPresentation.jump(to: 0) }
            dialOpacity.jump(to: 1)
            dialPresentation.animate(to: target, at: now,
                                     motion: target > 0 ? CameraMotionTokens.dialAppear : CameraMotionTokens.dialDisappear)
        }
    }

    /// Termina la grabación en curso, por ejemplo al salir de la pantalla.
    func stopRecordingIfNeeded() {
        guard isRecording else { return }
        endRecording()
    }

    var isRecordingPaused: Bool { recordingPauseDate != nil }

    /// Tiempo grabado hasta `date`, sin las pausas: es lo que dura el vídeo.
    func recordingElapsed(at date: Date) -> TimeInterval {
        guard let start = recordingStartDate else { return 0 }
        let openPause = recordingPauseDate.map { date.timeIntervalSince($0) } ?? 0
        return max(date.timeIntervalSince(start) - recordingPausedDuration - openPause, 0)
    }

    /// El botón izquierdo de la barra inferior pausa y reanuda mientras se graba (diseño v2, Recording). Es un interruptor:
    /// en pausa, su icono pasa a amarillo.
    func toggleRecordingPause() {
        guard isRecording else { return }
        let now = Date()
        if let pauseStart = recordingPauseDate {
            recordingPausedDuration += now.timeIntervalSince(pauseStart)
            recordingPauseDate = nil
            emitHaptic(CameraMotionTokens.optionOffHaptic)
        } else {
            recordingPauseDate = now
            emitHaptic(CameraMotionTokens.optionOnHaptic)
        }
        capture?.setRecordingPaused(isRecordingPaused)
        updateHighlights()
    }

    private func endRecording() {
        recordingStartDate = nil
        recordingPauseDate = nil
        recordingPausedDuration = 0
        capture?.stopRecording()
        updateHighlights()
    }

    /// Giro que deja derecha la foto o el vídeo: 90° en vertical, como los fotogramas de la vista previa.
    private var captureRotationAngle: CGFloat { CGFloat(90 - deviceRotationDegrees) }

    // MARK: - Orientación

    /// La interfaz sigue en vertical; solo giran los iconos, como en la cámara del sistema. Boca arriba, boca abajo
    /// o del revés no cambian nada: se conserva la última orientación útil.
    func deviceRotated(toClockwiseDegrees degrees: Double) {
        guard degrees != deviceRotationDegrees else { return }
        deviceRotationDegrees = degrees
        let target = degrees - CameraMotionTokens.documentIconRotationDegrees
        let now = clock()
        guard reduceMotion else {
            iconRotation.animate(to: target, at: now, motion: CameraMotionTokens.iconRotation)
            return
        }
        // Sin giro: se desvanecen, cambian de orientación mientras no se ven y vuelven a aparecer
        let fade = CameraMotionTokens.iconOrientationFade
        iconFadeTask?.cancel()
        iconOpacity.animate(to: 0, at: now, motion: fade)
        iconFadeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(fade.duration))
            guard !Task.isCancelled, let self else { return }
            iconRotation.jump(to: target)
            iconOpacity.animate(to: 1, at: clock(), motion: fade)
        }
    }

    // MARK: - Hoja de ajustes

    func toggleSettingsSheet() {
        isSettingsSheetShown ? hideSettingsSheet() : showSettingsSheet()
    }

    func showSettingsSheet() {
        guard !isSettingsSheetShown else { return }
        isCaptureSettingsShown = false
        isFilterStripShown = false
        shownParameterPanel = nil
        isSettingsSheetShown = true
        // Se abre siempre por las tres primeras filas, las del documento
        settingsScroll.jump(to: 0)
        settingsScrollOffset = 0
        animateSheet(to: 1, motion: CameraMotionTokens.sheetAppear)
    }

    func hideSettingsSheet() {
        guard isSettingsSheetShown else { return }
        isSettingsSheetShown = false
        sheetDragStartPresentation = nil
        settingsScrollDragStart = nil
        sheetDragTranslationOrigin = 0
        isSettingsScrollDragging = false
        hideSettingsScrollIndicator()
        optionPressAmounts = [:]
        animateSheet(to: 0, motion: CameraMotionTokens.sheetDisappear)
    }

    /// `translationY` en puntos de diseño, positivo hacia abajo. Deslizar hacia arriba, o hacia abajo con la hoja ya
    /// desplazada, recorre las filas de opciones; hacia abajo desde las primeras filas, baja la hoja para cerrarla.
    func sheetDragChanged(translationY: CGFloat) {
        guard isSettingsSheetShown else { return }
        lastSheetDragTranslation = translationY
        if sheetDragStartPresentation == nil, settingsScrollDragStart == nil, maximumSettingsScroll > 0,
           translationY < 0 || settingsScrollOffset > 0 {
            settingsScrollDragStart = settingsScrollOffset
            isSettingsScrollDragging = true
            showSettingsScrollIndicator()
        }
        if let start = settingsScrollDragStart {
            var offset = start - translationY
            let maximum = maximumSettingsScroll
            if offset < 0, !reduceMotion {
                // Ya en las primeras filas, el mismo gesto sigue bajando la hoja desde donde está el dedo, sin salto: el
                // desplazamiento se queda en 0 y la hoja cuenta la traslación desde aquí
                settingsScroll.jump(to: 0)
                settingsScrollOffset = 0
                settingsScrollDragStart = nil
                isSettingsScrollDragging = false
                hideSettingsScrollIndicator()
                sheetDragTranslationOrigin = start
            } else {
                // Más allá de los extremos, efecto goma como el de la hoja
                if offset < 0 { offset *= CGFloat(CameraMotionTokens.sheetRubberBand) }
                if offset > maximum { offset = maximum + (offset - maximum) * CGFloat(CameraMotionTokens.sheetRubberBand) }
                settingsScroll.jump(to: Double(offset))
                settingsScrollOffset = offset
                return
            }
        }
        guard !reduceMotion else { return }
        let start = sheetDragStartPresentation ?? sheetPresentation.value(at: clock())
        sheetDragStartPresentation = start
        let travel = Double(CameraMotionTokens.sheetTravel)
        var presentation = start - Double(translationY - sheetDragTranslationOrigin) / travel
        if presentation > 1 {
            presentation = 1 + (presentation - 1) * CameraMotionTokens.sheetRubberBand
        }
        sheetPresentation.jump(to: presentation)
        let armed = 1 - presentation >= CameraMotionTokens.sheetDismissFraction
        if armed != isSheetDismissArmed {
            isSheetDismissArmed = armed
            emitHaptic(CameraMotionTokens.sheetThresholdHaptic)
        }
    }

    func sheetDragEnded(predictedTranslationY: CGFloat) {
        if let start = settingsScrollDragStart {
            settingsScrollDragStart = nil
            isSettingsScrollDragging = false
            // Se asienta en una fila entera, la más cercana a donde iba el gesto
            let pitch = SettingsSheetLayout.rowPitch
            let projected = start - predictedTranslationY
            let target = min(max((projected / pitch).rounded() * pitch, 0), maximumSettingsScroll)
            animateSettingsScroll(to: target)
            return
        }
        guard let start = sheetDragStartPresentation else { return }
        sheetDragStartPresentation = nil
        isSheetDismissArmed = false
        let origin = sheetDragTranslationOrigin
        sheetDragTranslationOrigin = 0
        let projected = start - Double(predictedTranslationY - origin) / Double(CameraMotionTokens.sheetTravel)
        if 1 - projected >= CameraMotionTokens.sheetDismissFraction {
            hideSettingsSheet()
        } else {
            sheetPresentation.animate(to: 1, at: clock(), motion: CameraMotionTokens.sheetSettle)
        }
    }

    /// El sistema canceló el gesto sin terminarlo (otra vista lo tomó, la opción bajo el dedo dejó de recibir toques…):
    /// se asienta como si el dedo se hubiera soltado donde estaba, para que el siguiente gesto no empiece con el anterior.
    func sheetDragCancelled() {
        guard settingsScrollDragStart != nil || sheetDragStartPresentation != nil else { return }
        sheetDragEnded(predictedTranslationY: lastSheetDragTranslation)
    }

    /// Una fila más arriba o más abajo (acción de desplazamiento de VoiceOver). Devuelve si se movió.
    @discardableResult
    func scrollSettingsSheet(rows: Int) -> Bool {
        let pitch = SettingsSheetLayout.rowPitch
        let target = min(max(settingsScrollOffset + CGFloat(rows) * pitch, 0), maximumSettingsScroll)
        guard abs(target - settingsScrollOffset) > 0.5 else { return false }
        animateSettingsScroll(to: target)
        return true
    }

    private var maximumSettingsScroll: CGFloat {
        SettingsSheetLayout.maximumScroll(optionCount: SettingsSheetOption.allCases.count)
    }

    private func animateSettingsScroll(to target: CGFloat) {
        if reduceMotion {
            settingsScroll.jump(to: Double(target))
        } else {
            settingsScroll.animate(to: Double(target), at: clock(), motion: CameraMotionTokens.sheetSettle)
        }
        settingsScrollOffset = target
        showSettingsScrollIndicator()
        // Se desvanece tras asentarse y una pausa en reposo
        let settle = reduceMotion ? Duration.zero : .seconds(CameraMotionTokens.sheetSettle.duration)
        settingsScrollIndicatorHideTask = Task { [weak self] in
            try? await Task.sleep(for: settle + CameraMotionTokens.settingsScrollIndicatorIdleDelay)
            guard !Task.isCancelled, let self else { return }
            hideSettingsScrollIndicator()
        }
    }

    private func showSettingsScrollIndicator() {
        settingsScrollIndicatorHideTask?.cancel()
        settingsScrollIndicatorHideTask = nil
        isSettingsScrollIndicatorShown = true
    }

    /// Lo llama la pausa en reposo; mientras el dedo desplaza las opciones, el indicador se queda.
    func hideSettingsScrollIndicator() {
        settingsScrollIndicatorHideTask?.cancel()
        settingsScrollIndicatorHideTask = nil
        guard !isSettingsScrollDragging else { return }
        isSettingsScrollIndicatorShown = false
    }

    func setOptionPressed(_ isPressed: Bool, index: Int) {
        var value = optionPressAmounts[index] ?? AnimatedValue(0)
        guard value.target != (isPressed ? 1 : 0) else { return }
        value.animate(to: isPressed ? 1 : 0, at: clock(), motion: isPressed ? CameraMotionTokens.pressIn : CameraMotionTokens.pressOut)
        optionPressAmounts[index] = value
    }

    /// Obturación abre su panel; macro y nivel se encienden (en amarillo) y se apagan (en blanco); el resto aún no tiene panel.
    func toggleOption(_ index: Int) {
        guard let option = SettingsSheetOption(rawValue: index) else { return }
        if option.opensPanel {
            showParameterPanel(option)
            return
        }
        guard option.isToggle else { return }
        settingsOptionsOn[index].toggle()
        let isOn = settingsOptionsOn[index]
        var value = optionHighlightAmounts[index] ?? AnimatedValue(0)
        value.animate(to: isOn ? 1 : 0, at: clock(), motion: CameraMotionTokens.optionHighlight)
        optionHighlightAmounts[index] = value
        emitHaptic(isOn ? CameraMotionTokens.optionOnHaptic : CameraMotionTokens.optionOffHaptic)
    }

    func isOptionOn(_ option: SettingsSheetOption) -> Bool { settingsOptionsOn[option.rawValue] }

    /// Cambia de perfil: guarda los ajustes del actual y recupera los del elegido (los de partida si nunca se usó).
    func selectCaptureProfile(_ profile: CaptureProfile) {
        guard profile != captureProfile else { return }
        savedProfiles[captureProfile] = CaptureProfileSettings(parameters: parameters, settingsOptionsOn: settingsOptionsOn)
        captureProfile = profile
        let restored = savedProfiles[profile] ?? CaptureProfileSettings()
        parameters = restored.parameters
        let now = clock()
        for index in settingsOptionsOn.indices where settingsOptionsOn[index] != restored.settingsOptionsOn[index] {
            var value = optionHighlightAmounts[index] ?? AnimatedValue(0)
            value.animate(to: restored.settingsOptionsOn[index] ? 1 : 0, at: now, motion: CameraMotionTokens.optionHighlight)
            optionHighlightAmounts[index] = value
        }
        settingsOptionsOn = restored.settingsOptionsOn
        emitHaptic(CameraMotionTokens.captureProfileHaptic)
    }

    /// Glifo y nombre de cada opción para el render, con el amarillo animado de los interruptores.
    private func settingsOptionContents(at time: TimeInterval) -> [Int: SettingsOptionContent] {
        var contents: [Int: SettingsOptionContent]
        if let cache = optionContentsCache, cache.optionsOn == settingsOptionsOn {
            contents = cache.contents
        } else {
            contents = Dictionary(uniqueKeysWithValues: SettingsSheetOption.allCases.map { option in
                let index = option.rawValue
                return (index, SettingsOptionContent(glyph: option.glyph(isOn: settingsOptionsOn[index]), label: option.title.uppercased()))
            })
            optionContentsCache = (settingsOptionsOn, contents)
        }
        for (index, amount) in optionHighlightAmounts {
            contents[index]?.highlight = amount.value(at: time)
        }
        return contents
    }

    // MARK: - Ajustes de captura

    func toggleCaptureSettings() {
        isCaptureSettingsShown ? hideCaptureSettings() : showCaptureSettings()
    }

    func showCaptureSettings() {
        // Con la hoja de ajustes abierta el botón no se ve; por si acaso, nunca se abren los dos a la vez
        guard !isCaptureSettingsShown, !isSettingsSheetShown else { return }
        isFilterStripShown = false
        shownParameterPanel = nil
        isCaptureSettingsShown = true
    }

    func hideCaptureSettings() {
        isCaptureSettingsShown = false
    }

    func setCaptureFormat(_ format: CaptureFileFormat) {
        guard format != captureSettings.format else { return }
        captureSettings.format = format
        if !areFiltersAvailable { isFilterStripShown = false }
        sendLookToCapture()
        updateHighlights()
        emitHaptic(CameraMotionTokens.captureSettingChangeHaptic)
    }

    func setCaptureContainer(_ container: CaptureContainer) {
        guard container != captureSettings.container else { return }
        captureSettings.container = container
        emitHaptic(CameraMotionTokens.captureSettingChangeHaptic)
    }

    /// Activarla pide el permiso de ubicación la primera vez; nunca se pide antes.
    func setLocationTagging(_ isOn: Bool) {
        guard isOn != captureSettings.tagsLocation else { return }
        captureSettings.tagsLocation = isOn
        capture?.setLocationTaggingEnabled(isOn)
        emitHaptic(CameraMotionTokens.captureSettingChangeHaptic)
    }

    /// `value` en [0, 1]. Suena un tic cada vez que el mando pasa por una marca del carril, en ambos sentidos.
    func setCompression(_ value: Double) {
        guard captureSettings.format.allowsCompression else { return }
        let clamped = min(max(value, 0), 1)
        guard clamped != captureSettings.compression else { return }
        let slider = CaptureSettingsStyleSheet.compression
        let ticksBefore = slider.ticksReached(by: captureSettings.compression)
        captureSettings.compression = clamped
        if slider.ticksReached(by: clamped) != ticksBefore { emitHaptic(CameraMotionTokens.compressionTickHaptic) }
    }

    // MARK: - Paneles de parámetro

    /// Cierra la hoja de ajustes y abre el panel del parámetro en la barra inferior.
    func showParameterPanel(_ option: SettingsSheetOption) {
        guard option.opensPanel, shownParameterPanel != option else { return }
        hideSettingsSheet()
        isCaptureSettingsShown = false
        isFilterStripShown = false
        shownParameterPanel = option
        emitHaptic(CameraMotionTokens.parameterModeHaptic)
    }

    /// `returningToSettings`: el botón de volver vuelve a abrir la hoja; tocar fuera solo cierra el panel.
    func hideParameterPanel(returningToSettings: Bool = false) {
        guard shownParameterPanel != nil else { return }
        shownParameterPanel = nil
        if returningToSettings { showSettingsSheet() }
    }

    /// Obturación: modo, tiempo, ángulo y bloqueo.
    var shutterSettings: ShutterSettings { parameters.shutter }

    func parameterPanelContent(_ option: SettingsSheetOption) -> ParameterPanelContent {
        parameters.content(for: option, captureMode: captureMode)
    }

    /// Mover la escala elige ese valor y pasa a manual. Suena un tic por cada marca que cambia.
    func setParameterIndex(_ index: Int, for option: SettingsSheetOption) {
        emitHaptic(parameters.setIndex(index, for: option, captureMode: captureMode))
    }

    func stepParameter(_ option: SettingsSheetOption, by delta: Int) {
        emitHaptic(parameters.step(by: delta, for: option, captureMode: captureMode))
    }

    func selectParameterChip(_ action: ParameterChipAction, for option: SettingsSheetOption) {
        emitHaptic(parameters.select(action, for: option, captureMode: captureMode))
    }

    func resetParameter(_ option: SettingsSheetOption) {
        emitHaptic(parameters.reset(option, captureMode: captureMode))
    }

    func toggleParameterLock(_ option: SettingsSheetOption) {
        emitHaptic(parameters.toggleLock(option))
    }

    /// Botón contextual de abajo del panel. Ningún parámetro declara todavía acciones (las elige el autor): cuando las
    /// haya, cada una se resuelve aquí por su `id`.
    func performParameterContextAction(_ id: String, for option: SettingsSheetOption) {}

    // MARK: - Paneles contextuales

    /// El histograma aparece mientras se ajusta algo de la exposición y se queda si se fija (diseño v2, Contextual).
    var isHistogramShown: Bool {
        guard !isSettingsSheetShown else { return false }
        return isHistogramPinned || shownParameterPanel.map(Self.exposureOptions.contains) == true
    }

    private static let exposureOptions: Set<SettingsSheetOption> = [.shutter, .iso, .exposureCompensation, .aperture]

    func toggleHistogramPin() {
        isHistogramPinned.toggle()
        emitHaptic(isHistogramPinned ? CameraMotionTokens.optionOnHaptic : CameraMotionTokens.optionOffHaptic)
    }

    // MARK: - CameraSceneStateProvider

    var wantsHistogram: Bool { isHistogramShown }

    func histogramSampled(_ histogram: Histogram) {
        self.histogram = histogram
    }

    func sceneState(at time: TimeInterval) -> CameraSceneState {
        // La cúpula del selector lleva la escala del zoom en lugar de las marcas del documento
        CameraSceneState(dialPresentation: dialPresentation.value(at: time),
                         dialOpacity: dialOpacity.value(at: time),
                         dialRotationDegrees: 0,
                         pressAmounts: pressAmounts.mapValues { $0.value(at: time) },
                         settingsSheet: SettingsSheetState(presentation: sheetPresentation.value(at: time),
                                                           opacity: sheetOpacity.value(at: time),
                                                           optionPressAmounts: optionPressAmounts.mapValues { $0.value(at: time) },
                                                           optionOnAmounts: optionOnAmounts.mapValues { $0.value(at: time) },
                                                           growth: sheetGrowth.value(at: time),
                                                           optionContents: settingsOptionContents(at: time),
                                                           scrollOffset: settingsScroll.value(at: time)),
                         iconRotationDegrees: iconRotation.value(at: time),
                         iconOpacity: iconOpacity.value(at: time),
                         iconActiveAmounts: iconActiveAmounts.mapValues { $0.value(at: time) },
                         iconSymbols: Dictionary(uniqueKeysWithValues: CameraControl.allCases.compactMap { control in
                             symbolName(of: control).map { (control, $0) }
                         }),
                         iconTints: [.flash: flashMode.tint],
                         disabledIcons: areFiltersAvailable ? [] : [.filters],
                         captureFrame: currentCaptureFrame(at: time),
                         previewFilter: effectiveFilter,
                         recordButtonAmount: recordButtonAmount.value(at: time),
                         zoomDial: ZoomDialState(zoom: Double(zoomFactor), layout: lensLayout))
    }

    // MARK: - Privado

    /// La hoja crece desde la píldora Foto/Vídeo y vuelve a ella; el arrastre solo la desplaza. Con «Reducir movimiento»
    /// aparece y desaparece por fundido, a tamaño completo y en su sitio.
    private func animateSheet(to target: Double, motion: MotionCurve) {
        let now = clock()
        if reduceMotion {
            // Si estaba recogida, su opacidad sigue en 1: sin bajarla a 0 aparecería de golpe
            if sheetGrowth.value(at: now) < 0.0001 { sheetOpacity.jump(to: 0) }
            sheetGrowth.jump(to: 1)
            sheetPresentation.jump(to: 1)
            sheetOpacity.animate(to: target, at: now, motion: CameraMotionTokens.sheetCrossfade)
        } else {
            // Si antes se ocultó por fundido sigue a tamaño completo con opacidad 0: se recoge para que crezca desde la píldora
            if sheetOpacity.value(at: now) < 0.0001 { sheetGrowth.jump(to: 0) }
            sheetOpacity.jump(to: 1)
            if target > 0 { sheetPresentation.jump(to: 1) }
            sheetGrowth.animate(to: target, at: now, motion: motion)
        }
    }

    private func emitHaptic(_ token: HapticToken?) {
        guard let token else { return }
        hapticSequence += 1
        hapticCue = HapticCue(token: token, sequence: hapticSequence)
    }
}
