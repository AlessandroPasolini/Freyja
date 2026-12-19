import CoreGraphics
import Foundation

nonisolated struct PressFeedbackToken: Sendable {
    let scale: CGFloat
    /// Opacidad a la que baja el elemento mientras está pulsado.
    let opacity: CGFloat
    /// Fracción de luminosidad que pierde el elemento mientras está pulsado: 0 = sin oscurecer.
    var darkening: CGFloat = 0
}

/// Respuesta háptica, independiente de SwiftUI: la pantalla la traduce a `SensoryFeedback`.
nonisolated enum HapticToken: Hashable, Sendable {
    /// Golpe breve; `sharpness` 0 = blando (goma), 1 = rígido (metal). `intensity` en [0, 1].
    case impact(sharpness: Double, intensity: Double)
    /// El tic del sistema para elegir entre valores discretos.
    case selection
}

/// Decisiones de interacción de Freyja. No vienen del .pxd: se editan aquí a mano.
nonisolated enum CameraMotionTokens {
    /// Recorrido de entrada del selector: altura de la cúpula más un margen para que salga entera de detrás de la barra.
    /// El selector ya no se abre desde la interfaz (el zoom es con pellizco), pero el render lo conserva para el estado del documento.
    static let dialTravel: CGFloat = CameraShapes[.lensDialDome].bounds.height + 6
    static let dialFadeStartDegrees = 34.0
    static let dialFadeEndDegrees = 42.0

    // MARK: - Escala del zoom (sobre la cúpula del selector)

    /// Grados de escala por cada duplicación del zoom: de 0,5× a 2× caben en la parte visible de la cúpula.
    static let zoomDialDegreesPerDoubling = 20.0
    /// Las marcas cortas son las de las lentes acortadas y más tenues (tamaños en `ZoomDialMetrics`).
    static let zoomDialMinorTickLength: CGFloat = 0.55
    static let zoomDialMinorTickOpacity: CGFloat = 0.55
    /// Alrededor de la marca del centro el valor actual sustituye a los textos de las lentes, que se desvanecen.
    static let zoomDialCenterClearDegrees = 9.0
    /// La rueda del zoom se desvanece a lo largo de estos grados antes de que sus marcas toquen la barra inferior.
    static let zoomDialFadeDegrees = 14.0
    /// La escala sube desde detrás de la barra inferior al empezar a hacer zoom y se recoge cuando deja de usarse.
    static let dialAppear = MotionCurve(duration: 0.32, x1: 0.05, y1: 0.7, x2: 0.1, y2: 1.0)
    static let dialDisappear = MotionCurve(duration: 0.26, x1: 0.3, y1: 0.0, x2: 0.8, y2: 0.15)
    /// Con «Reducir movimiento» aparece y desaparece por fundido, sin desplazarse.
    static let dialCrossfade = MotionCurve(duration: 0.2, x1: 0.4, y1: 0.0, x2: 0.2, y2: 1.0)
    /// Tiempo sin tocar el zoom tras el que la escala se recoge.
    static let dialIdleDelay: Duration = .seconds(1.5)
    /// Al soltar a menos de estos grados de una lente, la escala se queda en ella.
    static let zoomDialSnapDegrees = 1.5

    static let pressIn = MotionCurve(duration: 0.1, x1: 0.25, y1: 0.1, x2: 0.25, y2: 1.0)
    /// y2 > 1: rebote leve al soltar.
    static let pressOut = MotionCurve(duration: 0.34, x1: 0.17, y1: 0.89, x2: 0.32, y2: 1.25)
    static let glassPress = PressFeedbackToken(scale: 0.94, opacity: 1)
    /// El obturador no cambia de tamaño al pulsarlo: se oscurece.
    static let shutterPress = PressFeedbackToken(scale: 1, opacity: 1, darkening: 0.35)
    /// Los iconos de la barra superior tampoco: se oscurecen y, al soltar, cambian de color (`activeIconColor`).
    static let iconPress = PressFeedbackToken(scale: 1, opacity: 1, darkening: 0.55)

    // MARK: - Iconos de la barra superior

    /// Color de un icono encendido. Su halo pasa al mismo color con la opacidad del documento. Es el amarillo del sistema en sRGB.
    static let activeIconColor = RGBA(red: 1, green: 0.8, blue: 0, alpha: 1)
    /// Fundido entre el icono blanco y el amarillo.
    static let iconToggle = MotionCurve(duration: 0.18, x1: 0.25, y1: 0.1, x2: 0.25, y2: 1.0)
    /// Color del flash en modo linterna (siempre encendida): el rojo del sistema en sRGB.
    static let warningIconColor = RGBA(red: 1, green: 0.231, blue: 0.188, alpha: 1)
    /// Grosor de los símbolos de la app, que sustituyen a los del documento; se dibujan en escala mediana
    /// y al mismo cuerpo que el símbolo del documento en esa posición.
    static let appSymbolWeight = GlyphWeight.medium
    /// Opacidad de un icono desactivado (filtros con RAW).
    static let disabledIconOpacity: CGFloat = 0.3

    // MARK: - Proporción, cuadrícula y filtros

    /// Cambio de proporción: las barras se deslizan con suavidad de entrada y de salida hasta su nuevo sitio, y la imagen
    /// las acompaña. Con «Reducir movimiento» el cambio es inmediato.
    static let aspectRatioChange = MotionCurve(duration: 0.5, x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0)

    // MARK: - Arranque

    /// Cortina negra del arranque: sale de lado (izquierda o derecha, al azar) cuando hay permiso de cámara.
    /// Con «Reducir movimiento» se desvanece.
    static let launchCoverReveal = MotionCurve(duration: 0.5, x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0)
    /// Aviso de que el vídeo se grabará sin sonido (sin permiso de micrófono).
    static let microphoneWarningDuration: Duration = .seconds(3)
    /// Tiempo que se ve el nombre de la proporción tras elegirla.
    static let aspectRatioLabelDuration: Duration = .seconds(1.6)
    /// Del borde superior de la toma, o del área segura si la toma llega más arriba (la Dynamic Island), al nombre de la
    /// proporción, en puntos de diseño.
    static let aspectRatioLabelTopMargin: CGFloat = 15
    /// Líneas de la cuadrícula: blancas y semitransparentes, de un punto de vista de grosor.
    static let gridLineOpacity = 0.45
    static let gridLineWidth: CGFloat = 1
    /// Trazo discontinuo de la guía áurea, en puntos de vista (trazo, hueco), como el SVG de referencia.
    static let goldenGridDash: [CGFloat] = [6, 3]
    /// Selector de filtros: entra subiendo desde la barra inferior.
    static let filterStripAppear = MotionCurve(duration: 0.3, x1: 0.05, y1: 0.7, x2: 0.1, y2: 1.0)
    static let filterStripDisappear = MotionCurve(duration: 0.2, x1: 0.3, y1: 0.0, x2: 0.8, y2: 0.15)
    /// Carrusel de filtros (diseño v2): recorrido mínimo para que un toque no se tome por arrastre, y curva con la que
    /// la fila se asienta en el filtro elegido.
    static let filterCarouselDragThreshold: CGFloat = 8
    static let filterCarouselSettle = MotionCurve(duration: 0.3, x1: 0.2, y1: 0.8, x2: 0.3, y2: 1.0)
    /// Histograma: parte de cada hueco que ocupa la barra (barras gruesas, como la referencia del autor) y opacidad del
    /// gris de la luminancia, detrás de los colores.
    static let histogramBarFill: CGFloat = 0.8
    static let histogramLuminanceOpacity = 0.45

    // MARK: - Obturador en modo vídeo

    /// Fundido entre el obturador de foto y el botón de grabar al cambiar de modo.
    static let recordButtonCrossfade = MotionCurve(duration: 0.2, x1: 0.4, y1: 0.0, x2: 0.2, y2: 1.0)
    /// Radio, en píxeles de `RecordButton.png` (1432 px de lado), del borde exterior del aro: coincide con el aro del obturador.
    static let recordButtonRingRadiusPixels: CGFloat = 686
    static let recordButtonImagePixels: CGFloat = 1432

    // MARK: - Orientación

    /// Giro horario de los iconos en el documento respecto a su posición vertical: el .pxd los dibuja para el iPhone
    /// en horizontal, girado a la izquierda (parte superior del teléfono a la izquierda).
    static let documentIconRotationDegrees = 90.0
    /// Giro de los iconos al cambiar la orientación del teléfono.
    static let iconRotation = MotionCurve(duration: 0.4, x1: 0.25, y1: 0.1, x2: 0.25, y2: 1.0)
    /// Con «Reducir movimiento» los iconos no giran: se desvanecen, cambian de orientación y vuelven a aparecer.
    static let iconOrientationFade = MotionCurve(duration: 0.15, x1: 0.4, y1: 0.0, x2: 0.2, y2: 1.0)

    // MARK: - Captura

    /// Zoom máximo, en factores del gran angular; la cámara lo limita además a lo que admita el dispositivo.
    static let maximumZoomFactor: CGFloat = 10

    // MARK: - Hoja de ajustes

    /// La hoja crece desde la píldora Foto/Vídeo (y vuelve a ella): entra desacelerando y sale acelerando, más rápida.
    static let sheetAppear = MotionCurve(duration: 0.46, x1: 0.05, y1: 0.7, x2: 0.1, y2: 1.0)
    static let sheetDisappear = MotionCurve(duration: 0.26, x1: 0.3, y1: 0.0, x2: 0.8, y2: 0.15)
    /// Vuelta a su sitio cuando el arrastre no basta para cerrarla.
    static let sheetSettle = MotionCurve(duration: 0.3, x1: 0.2, y1: 0.0, x2: 0.0, y2: 1.0)
    /// Con «Reducir movimiento» la hoja aparece y desaparece por fundido, sin desplazarse.
    static let sheetCrossfade = MotionCurve(duration: 0.2, x1: 0.4, y1: 0.0, x2: 0.2, y2: 1.0)
    /// De su sitio a fuera del lienzo, con margen para el halo del asa.
    static let sheetTravel: CGFloat = CameraStyleSheet.canvasSize.height - CameraShapes[.settingsSheet].bounds.minY + 12
    /// Centro de la escala al abrir y cerrar la hoja: la píldora Foto/Vídeo, el botón central de abajo.
    static let sheetGrowthAnchor = CGPoint(x: CameraShapes[.glassPillBase].bounds.midX, y: CameraShapes[.glassPillBase].bounds.midY)
    /// Escala de partida: la hoja sale del ancho de la píldora.
    static let sheetInitialScale: CGFloat = CameraShapes[.glassPillBase].bounds.width / CameraShapes[.settingsSheet].bounds.width
    /// Fracción del crecimiento en la que la hoja ya es opaca: así no se ve una miniatura de la hoja sobre la píldora.
    static let sheetGrowthFadeFraction = 0.35
    /// Fracción del recorrido (proyectada con la velocidad del gesto) a partir de la cual soltar la cierra.
    static let sheetDismissFraction = 0.3
    /// Fracción del arrastre hacia arriba que se aplica: la hoja ya está en su tope.
    static let sheetRubberBand = 0.12

    /// Indicador de desplazamiento de la hoja (decisión del autor, 19/12/2026): cápsula fina, como la de iOS, que solo se
    /// ve mientras las opciones se desplazan. El .pxd no lo dibuja; las medidas son de diseño (720 pt de ancho).
    static let settingsScrollIndicatorWidth: CGFloat = 6
    /// Separación desde el borde derecho de la hoja y desde los extremos de la ventana de opciones.
    static let settingsScrollIndicatorInset: CGFloat = 14
    /// Largo mínimo, para que siga viéndose con muchas filas o al estirar más allá de un extremo.
    static let settingsScrollIndicatorMinimumLength: CGFloat = 40
    /// Blanco de baja opacidad: no es un interruptor, así que nunca va en amarillo.
    static let settingsScrollIndicatorOpacity = 0.35
    static let settingsScrollIndicatorAppear = MotionCurve(duration: 0.15, x1: 0.25, y1: 0.1, x2: 0.25, y2: 1.0)
    static let settingsScrollIndicatorDisappear = MotionCurve(duration: 0.4, x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0)
    /// Pausa en reposo, después de asentarse, antes de que el indicador se desvanezca.
    static let settingsScrollIndicatorIdleDelay: Duration = .seconds(0.8)

    static let optionPress = PressFeedbackToken(scale: 0.93, opacity: 1)
    static let optionToggle = MotionCurve(duration: 0.18, x1: 0.25, y1: 0.1, x2: 0.25, y2: 1.0)
    /// Opciones de la app en la hoja: el glifo usa la receta de los iconos de la barra superior (color y halo) y, encendido,
    /// pasa al mismo amarillo con el halo recoloreado (`activeIconColor`), como ellos. Apagado es siempre blanco.
    static let settingsOptionGlyphRecipeIcon = ShapeTag.iconFilters
    /// Texto en lugar de símbolo (ISO): fuente del sistema delgada, con la altura de mayúscula como fracción del alto del
    /// glifo del documento y un tracking amplio, en fracción del cuerpo.
    static let settingsOptionTextGlyphWeight = GlyphWeight.thin
    static let settingsOptionTextGlyphCapHeight: CGFloat = 0.52
    static let settingsOptionTextGlyphTracking: CGFloat = 0.16
    /// Ancho máximo del nombre de una opción: un 90 % del paso entre columnas. Los nombres largos («BALANCE DE BLANCOS»)
    /// reducen su cuerpo para caber sin tocar el de al lado.
    static let settingsOptionLabelMaxWidth: CGFloat =
        (CameraShapes[.settingsOption1Circle].bounds.midX - CameraShapes[.settingsOption0Circle].bounds.midX) * 0.9
    /// Fundido del glifo entre blanco (apagado) y amarillo (encendido) en macro y nivel.
    static let optionHighlight = MotionCurve(duration: 0.18, x1: 0.25, y1: 0.1, x2: 0.25, y2: 1.0)
    /// Opacidad del glifo y del texto de una opción apagada; el círculo no cambia, así la cuadrícula conserva su ritmo.
    static let optionOffOpacity: CGFloat = 0.35

    // MARK: - Ajustes de captura

    /// Margen, en puntos de diseño, entre el globo y los bordes del lienzo: el popover ocupa casi todo el ancho.
    static let captureSettingsMargin: CGFloat = 20
    /// Distancia, en puntos de diseño, entre la punta de la cola y el cristal del botón que lo abre.
    static let captureSettingsAnchorGap: CGFloat = 10
    /// El globo crece desde la punta de la cola, como un popover del sistema, y se recoge más rápido.
    static let captureSettingsAppear = MotionCurve(duration: 0.34, x1: 0.05, y1: 0.7, x2: 0.1, y2: 1.0)
    static let captureSettingsDisappear = MotionCurve(duration: 0.2, x1: 0.3, y1: 0.0, x2: 0.8, y2: 0.15)
    /// Escala de partida (y de salida) respecto a la punta de la cola.
    static let captureSettingsInitialScale: CGFloat = 0.6
    /// Con «Reducir movimiento» aparece y desaparece por fundido, sin cambiar de tamaño.
    static let captureSettingsCrossfade = MotionCurve(duration: 0.2, x1: 0.4, y1: 0.0, x2: 0.2, y2: 1.0)
    /// Peso de la flecha de cada menú, a juego con el trazo del documento.
    static let captureSettingsChevronWeight = GlyphWeight.semibold

    // MARK: - Paneles de parámetro

    /// El panel sube desde el borde inferior sobre la barra, como la tira de filtros, y baja más rápido.
    static let parameterPanelAppear = MotionCurve(duration: 0.3, x1: 0.05, y1: 0.7, x2: 0.1, y2: 1.0)
    static let parameterPanelDisappear = MotionCurve(duration: 0.2, x1: 0.3, y1: 0.0, x2: 0.8, y2: 0.15)
    /// Con «Reducir movimiento» aparece y desaparece por fundido, sin desplazarse.
    static let parameterPanelCrossfade = MotionCurve(duration: 0.2, x1: 0.4, y1: 0.0, x2: 0.2, y2: 1.0)
    /// Donde la toma invade el panel no hay fondo negro: un velo negro tapa los controles de debajo y da contraste.
    static let parameterPanelVeilOpacity = 0.72
    /// Halo negro de textos y marcas, como el de los iconos de la barra superior pero en negro: sobre el negro no se ve
    /// y sobre la imagen separa el contenido del fondo. Opacidad y radio en puntos de diseño.
    static let parameterPanelHaloOpacity = 0.6
    static let parameterPanelHaloRadius: CGFloat = 6
    /// Gris del círculo de los botones redondos (volver, candado): el de los paneles de referencia, sobre negro.
    static let parameterPanelButtonGray = 0.16
    /// Opacidad de las marcas lejanas del centro de la escala; las del centro son blancas del todo.
    static let parameterPanelFarTickOpacity = 0.25
    /// Punto gris que señala el valor de partida de la escala, como en los paneles de referencia.
    static let parameterPanelDefaultDotOpacity = 0.6
    /// Los extremos escritos bajo la escala, en gris claro: son referencia, no el valor.
    static let parameterPanelRangeOpacity = 0.55
    /// Opacidad de lo que no se puede tocar: la escala en Auto o Bulb, y todo salvo el candado con el panel bloqueado.
    static let parameterPanelInactiveOpacity = 0.35
    /// Al pasar por cada marca de la escala.
    static let parameterScaleTickHaptic = HapticToken.selection
    /// Elegir Auto o Bulb, o pasar entre tiempo y ángulo.
    static let parameterModeHaptic = HapticToken.selection
    /// Bloquear o desbloquear: firme al bloquear, suave al soltar, como un interruptor.
    static let parameterLockHaptic = HapticToken.impact(sharpness: 1, intensity: 0.6)
    static let parameterUnlockHaptic = HapticToken.impact(sharpness: 0.2, intensity: 0.45)

    // MARK: - Respuesta háptica
    // Una sola respuesta por gesto: los controles momentáneos responden al tocar, los que cambian un estado
    // responden al confirmarlo, y encender se siente más firme que apagar.

    static let touchDownHaptic = HapticToken.impact(sharpness: 0.2, intensity: 0.4)
    static let shutterHaptic = HapticToken.impact(sharpness: 1, intensity: 0.75)
    static let optionOnHaptic = HapticToken.impact(sharpness: 1, intensity: 0.6)
    static let optionOffHaptic = HapticToken.impact(sharpness: 0.2, intensity: 0.45)
    /// Al cruzar el umbral de cierre mientras se arrastra la hoja, en ambos sentidos: indica qué hará soltar.
    static let sheetThresholdHaptic = HapticToken.selection
    static let captureModeHaptic = HapticToken.selection
    /// Cambiar de perfil (Photo, Cinema, Press) en la hoja de ajustes.
    static let captureProfileHaptic = HapticToken.selection
    /// Elegir otro valor en un menú del popover de ajustes de captura.
    static let captureSettingChangeHaptic = HapticToken.selection
    /// Al pasar el mando de compresión por cada marca de su carril.
    static let compressionTickHaptic = HapticToken.selection
    /// Al pasar por una lente mientras se hace zoom.
    static let lensStopHaptic = HapticToken.selection
}
