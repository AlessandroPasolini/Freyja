import CoreGraphics
import Foundation

/// Cómo se decide un parámetro de captura. Cada parámetro usa los modos que tienen sentido para él.
nonisolated enum ParameterMode: String, Sendable {
    /// La cámara lo decide.
    case automatic
    /// Vale lo elegido en la escala.
    case manual
    /// Obturador abierto mientras se pulsa (solo obturación, solo foto).
    case bulb
    /// Enfoque automático único (AF-S) y continuo (AF-C).
    case autofocusSingle, autofocusContinuous
}

/// Valores de la escala de cada parámetro, sus textos y sus referencias. Por ahora solo los muestra su panel:
/// la captura todavía no los lee.
nonisolated enum ParameterCatalog {
    // MARK: - Balance de blancos

    /// Temperatura de color en kelvin, de 100 en 100.
    static let whiteBalanceKelvin: [Double] = Array(stride(from: 2000.0, through: 10000, by: 100))
    /// Referencias de luz: día, nublado y tungsteno.
    static let daylightKelvin = 5600.0
    static let cloudyKelvin = 6500.0
    static let tungstenKelvin = 3200.0

    static func kelvinText(_ kelvin: Double) -> String { "\(Int(kelvin.rounded())) K" }

    // MARK: - ISO

    /// Tercios de paso, de 25 a 6400.
    static let iso: [Double] = [25, 32, 40, 50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600,
                                2000, 2500, 3200, 4000, 5000, 6400]
    static let isoReferences: [Double] = [100, 400, 800]

    static func isoText(_ iso: Double) -> String { "\(Int(iso.rounded()))" }

    // MARK: - Profundidad (distancia de enfoque)

    /// De infinito a 10 cm: la escala va de lejos a cerca, como el anillo de enfoque de un objetivo.
    static let focusDistances: [Double] = [.infinity, 10, 5, 3, 2, 1.5, 1, 0.7, 0.5, 0.3, 0.2, 0.15, 0.1]
    static let defaultFocusDistance = 2.0

    static func focusText(_ meters: Double) -> String {
        guard meters.isFinite else { return "∞" }
        return "\(meters.formatted(.number.precision(.fractionLength(1...2)))) m"
    }

    // MARK: - Tinte

    /// Del verde (negativo) al magenta (positivo), de 5 en 5.
    static let tint: [Double] = Array(stride(from: -100.0, through: 100, by: 5))
    /// Lo que se aplica al elegir Verde o Magenta desde Neutro: una corrección típica de fluorescente.
    static let tintReference = 20.0

    static func tintText(_ tint: Double) -> String { signedText(tint, fractionDigits: 0) }

    // MARK: - Compensación de exposición

    /// Tercios de paso, de −3 a +3 EV.
    static let exposureCompensation: [Double] = (-9...9).map { Double($0) / 3 }
    static let exposureCompensationReferences: [Double] = [-1, -1.0 / 3, 0, 1]

    /// «+0,3 EV», «−1,0 EV».
    static func exposureCompensationText(_ ev: Double) -> String { "\(signedText(ev, fractionDigits: 1)) EV" }
    /// Para los botones: «−1 EV», «−0,3 EV», «0 EV».
    static func exposureCompensationShortText(_ ev: Double) -> String {
        abs(ev) < 0.001 ? "0 EV" : "\(signedText(ev, fractionDigits: 0...1)) EV"
    }

    // MARK: - Apertura

    /// Tercios de paso, de f/1,4 a f/16. El iPhone tiene apertura fija: esto es la apertura simulada del efecto de profundidad.
    static let apertures: [Double] = [1.4, 1.6, 1.8, 2, 2.2, 2.5, 2.8, 3.2, 3.5, 4, 4.5, 5, 5.6, 6.3, 7.1, 8, 9, 10, 11, 13, 14, 16]
    static let apertureReferences: [Double] = [1.8, 2.8, 4]

    static func apertureText(_ fNumber: Double) -> String { "f/\(fNumber.formatted(.number.precision(.fractionLength(0...1))))" }

    // MARK: - Utilidades

    /// Índice del valor más cercano.
    static func index(of value: Double, in values: [Double]) -> Int {
        values.indices.min { abs(values[$0] - value) < abs(values[$1] - value) } ?? 0
    }

    /// Con signo siempre y con el signo menos tipográfico (−), como se escribe en fotografía; 0 va sin signo.
    private static func signedText(_ value: Double, fractionDigits: Int) -> String {
        signedText(value, fractionDigits: fractionDigits...fractionDigits)
    }

    private static func signedText(_ value: Double, fractionDigits: ClosedRange<Int>) -> String {
        let magnitude = abs(value).formatted(.number.precision(.fractionLength(fractionDigits)))
        if abs(value) < 0.0001 { return fractionDigits.lowerBound == 0 && fractionDigits.upperBound == 0 ? "0" : "+\(magnitude)" }
        return value < 0 ? "−\(magnitude)" : "+\(magnitude)"
    }
}

/// Colocación común de los paneles de parámetro en la rejilla de diseño (`DesignGrid`), en puntos de diseño. Los paneles
/// ocupan la barra inferior del documento: ahí la cámara tiene su fondo negro con casi todas las proporciones.
///
/// - Arriba: volver, el nombre del parámetro y reiniciar.
/// - En medio: el valor grande; debajo, la escala de marcas entre − y +, con sus extremos escritos debajo.
/// - Abajo: el candado y los botones centrales, que eligen modos, referencias o estados del parámetro.
nonisolated struct ParameterPanelLayout: Sendable {
    let grid: DesignGrid

    init(frame: CGRect = CameraShapes[.frostedBarBottom].bounds) {
        grid = DesignGrid(frame: frame)
    }

    var frame: CGRect { grid.frame }

    // Fila superior: dos botones redondos en las columnas de los lados y el título en las centrales
    var backButton: CGRect { grid.rect(column: 0.5, row: 0.5, columns: 3, rows: 4) }
    var title: CGRect { grid.rect(column: 4, row: 1, columns: 13, rows: 3) }
    var resetButton: CGRect { grid.rect(column: 17.5, row: 0.5, columns: 3, rows: 4) }

    // Valor y escala
    var value: CGRect { grid.rect(column: 4, row: 4.5, columns: 13, rows: 4) }
    var minusButton: CGRect { grid.rect(column: 0.5, row: 8.5, columns: 3, rows: 4) }
    var scale: CGRect { grid.rect(column: 4, row: 8.5, columns: 13, rows: 4) }
    var plusButton: CGRect { grid.rect(column: 17.5, row: 8.5, columns: 3, rows: 4) }
    /// Extremos de la escala, alineados con sus bordes.
    var minimumLabel: CGRect { grid.rect(column: 4, row: 12.5, columns: 6, rows: 2) }
    var maximumLabel: CGRect { grid.rect(column: 11, row: 12.5, columns: 6, rows: 2) }

    // Fila inferior: candado bajo volver y los botones centrales, centrados en el panel
    var lockButton: CGRect { grid.rect(column: 0.5, row: 15.5, columns: 3, rows: 4) }
    var chips: CGRect { grid.rect(column: 3.5, row: 15.5, columns: 14, rows: 4) }

    /// Una marca por módulo: el paso de la escala es el ancho de un módulo.
    var tickSpacing: CGFloat { grid.moduleWidth }
    var tickWidth: CGFloat { grid.moduleWidth * 0.12 }
    /// Alto de una marca; la elegida es más alta y todas se apoyan en la misma línea inferior.
    var tickHeight: CGFloat { grid.moduleHeight * 1.6 }
    var selectedTickHeight: CGFloat { scale.height * 0.6 }
    /// Punto que señala el valor de partida, por encima de su marca.
    var defaultDotDiameter: CGFloat { grid.moduleHeight * 0.5 }
    var defaultDotGap: CGFloat { grid.moduleHeight * 0.4 }

    /// Cápsulas de los botones centrales: alto dentro de su fila, separación y margen del texto.
    var chipHeight: CGFloat { chips.height * 0.7 }
    var chipSpacing: CGFloat { grid.moduleWidth * 0.3 }
    var chipTextInset: CGFloat { grid.moduleWidth * 0.45 }

    // Cuerpos de letra, en puntos de diseño, en proporción a la fila que ocupa cada texto
    var titleFontSize: CGFloat { title.height * 0.5 }
    var valueFontSize: CGFloat { value.height * 0.78 }
    var chipFontSize: CGFloat { chips.height * 0.3 }
    var rangeFontSize: CGFloat { minimumLabel.height * 0.55 }
    /// Tracking de los textos en mayúsculas, como el título de los paneles de referencia.
    var titleTracking: CGFloat { titleFontSize * 0.12 }
    var chipTracking: CGFloat { chipFontSize * 0.08 }
    /// Símbolos de los botones redondos, a algo menos de la mitad de su círculo.
    var roundButtonDiameter: CGFloat { min(backButton.width, backButton.height) }
    var roundButtonSymbolSize: CGFloat { roundButtonDiameter * 0.4 }
}
