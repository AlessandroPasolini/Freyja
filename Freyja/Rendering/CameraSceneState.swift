import Foundation

/// Lo que cambia entre fotogramas aparte del fondo. Los valores ya llevan aplicadas sus curvas.
nonisolated struct CameraSceneState: Sendable, Equatable {
    /// 0 = selector escondido bajo la barra inferior, 1 = en su sitio.
    var dialPresentation: Double
    /// Opacidad del selector; con «Reducir movimiento» la entrada es un fundido.
    var dialOpacity: Double
    var dialRotationDegrees: Double
    /// 0 = suelto, 1 = pulsado; puede salirse ligeramente de [0, 1] durante el rebote.
    var pressAmounts: [CameraControl: Double]
    var settingsSheet = SettingsSheetState.hidden
    /// Giro horario extra de los iconos respecto al documento, en grados. 0 = como en el .pxd (iPhone en horizontal);
    /// −90 = iPhone en vertical.
    var iconRotationDegrees = 0.0
    /// Con «Reducir movimiento» los iconos cambian de orientación por fundido en lugar de girar.
    var iconOpacity = 1.0
    /// Por icono de la barra superior: 0 = apagado (blanco, como en el documento), 1 = encendido (amarillo).
    var iconActiveAmounts: [CameraControl: Double] = [:]
    /// SF Symbol que la app dibuja en lugar del glifo del documento, por control. Vacío en el estado del documento.
    var iconSymbols: [CameraControl: String] = [:]
    /// Color de encendido por control; sin entrada, el amarillo (`activeIconColor`).
    var iconTints: [CameraControl: IconTint] = [:]
    /// Iconos atenuados porque su control no está disponible (filtros con RAW).
    var disabledIcons: Set<CameraControl> = []
    /// Toma en puntos de diseño: fuera de ella van las barras. `nil` = la del documento (4:3, entre las dos barras).
    var captureFrame: CGRect?
    /// Filtro aplicado a la imagen de la cámara.
    var previewFilter = CameraFilter.original
    /// 0 = obturador de foto (el del documento), 1 = botón de grabar del modo vídeo.
    var recordButtonAmount = 0.0
    /// Escala del zoom sobre la cúpula. `nil` = las marcas y textos del documento (el estado del documento).
    var zoomDial: ZoomDialState?

    /// El estado que representa Cámara copia.pxd: selector visible, en reposo, nada pulsado y la hoja de ajustes cerrada.
    static let designReference = CameraSceneState(dialPresentation: 1, dialOpacity: 1, dialRotationDegrees: 0, pressAmounts: [:])

    var isDialVisible: Bool { dialPresentation > 0.0001 && dialOpacity > 0.0001 }

    func pressAmount(of control: CameraControl) -> Double { pressAmounts[control] ?? 0 }
    func activeAmount(of control: CameraControl) -> Double { iconActiveAmounts[control] ?? 0 }
    func tint(of control: CameraControl) -> IconTint { iconTints[control] ?? .highlighted }
}

/// Hoja de ajustes de CámaraMenú.pxd.
nonisolated struct SettingsSheetState: Sendable, Equatable {
    /// Desplazamiento del arrastre: 1 = en su sitio, 0 = un recorrido entero hacia abajo. Por encima de 1 sube un poco
    /// (efecto goma).
    var presentation: Double
    /// Con «Reducir movimiento» la hoja aparece por fundido en su sitio.
    var opacity: Double
    /// Por índice de opción (orden de lectura): 0 = suelta, 1 = pulsada.
    var optionPressAmounts: [Int: Double]
    /// Por índice de opción: 1 = encendida (el aspecto del documento), 0 = apagada.
    var optionOnAmounts: [Int: Double]
    /// 0 = recogida en la píldora Foto/Vídeo, 1 = a tamaño completo. La hoja aparece y desaparece creciendo desde ahí.
    var growth = 1.0
    /// Glifo y nombre que la app dibuja en lugar de los del documento, por índice de opción. Vacío en el estado del
    /// documento, que conserva los glifos y el «LIVE» del .pxd.
    var optionContents: [Int: SettingsOptionContent] = [:]
    /// Desplazamiento vertical de las opciones en puntos de diseño (0 = las tres filas del documento). Las opciones que
    /// pasan de la novena repiten la receta de su columna filas más abajo (`SettingsSheetLayout`).
    var scrollOffset = 0.0

    static let hidden = SettingsSheetState(presentation: 1, opacity: 1, optionPressAmounts: [:], optionOnAmounts: [:], growth: 0)
    /// El estado que representa CámaraMenú.pxd: abierta, en reposo y con todas las opciones encendidas.
    static let designReference = SettingsSheetState(presentation: 1, opacity: 1, optionPressAmounts: [:], optionOnAmounts: [:])

    var isVisible: Bool { presentation > 0.0001 && opacity > 0.0001 && growth > 0.0001 }

    func pressAmount(ofOption index: Int) -> Double { optionPressAmounts[index] ?? 0 }
    func onAmount(ofOption index: Int) -> Double { optionOnAmounts[index] ?? 1 }
}

/// Una opción de la app en la hoja de ajustes.
nonisolated struct SettingsOptionContent: Sendable, Equatable {
    var glyph: SettingsOptionGlyph
    /// Ya traducido y en mayúsculas.
    var label: String
    /// 0 = blanco (apagado o sin interruptor), 1 = amarillo (encendido), como los iconos de la barra superior.
    var highlight = 0.0
}

protocol CameraSceneStateProvider: AnyObject {
    func sceneState(at time: TimeInterval) -> CameraSceneState
    /// Si algún panel muestra el histograma: solo entonces se mide.
    var wantsHistogram: Bool { get }
    func histogramSampled(_ histogram: Histogram)
}

/// La escala del zoom: zoom actual (gira la escala bajo el puntero) y lentes del teléfono.
nonisolated struct ZoomDialState: Sendable, Equatable {
    var zoom: Double
    var layout: LensLayout
}
