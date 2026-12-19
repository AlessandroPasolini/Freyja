import CoreGraphics
import Foundation

/// Lo que la app dibuja en el sitio del glifo de una opción de la hoja de ajustes.
nonisolated enum SettingsOptionGlyph: Hashable, Sendable {
    /// SF Symbols por orden de preferencia: se dibuja el primero que exista en el sistema. Así se puede pedir un símbolo
    /// que aún no está en todas las versiones sin quedarse sin icono.
    case symbol([String])
    /// Un texto en lugar de un símbolo (ISO), con la fuente del sistema delgada y tracking amplio.
    case text(String)
}

/// Las opciones de la hoja de ajustes, en orden de lectura (de izquierda a derecha y de arriba abajo): las nueve de la
/// rejilla de 3 × 3 de CámaraMenú.pxd y, desplazando la hoja, las siguientes (Zebra, decisión del autor del 18/12/2026).
nonisolated enum SettingsSheetOption: Int, CaseIterable, Sendable {
    /// `depth` es el panel «Enfoque» (antes «Profundidad»; A4): controla la distancia de enfoque, no la profundidad de campo.
    case shutter, whiteBalance, iso, depth, tint, exposureCompensation, aperture, macro, level, zebra

    /// Nombre de la opción en el idioma del dispositivo; la hoja lo escribe en mayúsculas.
    var title: String {
        switch self {
        case .shutter: String(localized: "Obturación")
        case .whiteBalance: String(localized: "Balance de blancos")
        case .iso: String(localized: "ISO")
        case .depth: String(localized: "Enfoque")
        case .tint: String(localized: "Tinte")
        case .exposureCompensation: String(localized: "Compensación")
        case .aperture: String(localized: "Apertura")
        case .macro: String(localized: "Macro")
        case .level: String(localized: "Nivel")
        case .zebra: String(localized: "Zebra")
        }
    }

    /// Macro, nivel y zebra se encienden y se apagan; el resto abre su panel de parámetro.
    var isToggle: Bool { self == .macro || self == .level || self == .zebra }

    var opensPanel: Bool { !isToggle }

    /// Los interruptores empiezan apagados.
    var isOnByDefault: Bool { false }

    /// `camera.aperture.closed`, `camera.aperture.open` y `circle.dotted.and.line.horizontal` no existen en SF Symbols de
    /// iOS 27: se piden primero y, mientras falten, se usa el más parecido que sí existe.
    func glyph(isOn: Bool) -> SettingsOptionGlyph {
        switch self {
        case .shutter: .symbol(["camera.aperture.closed", "timer"])
        case .whiteBalance: .symbol(["sun.dust.fill"])
        case .iso: .text("ISO")
        case .depth: .symbol(["scope"])
        case .tint: .symbol(["swirl.circle.righthalf.filled"])
        case .exposureCompensation: .symbol(["circle.lefthalf.filled.righthalf.striped.horizontal"])
        case .aperture: .symbol(["camera.aperture.open", "camera.aperture"])
        case .macro: .symbol([isOn ? "camera.macro" : "camera.macro.slash"])
        case .level: .symbol(["circle.dotted.and.line.horizontal", "circle.and.line.horizontal"])
        // Zebra marca las altas luces: el aviso de sobreexposición es lo más cercano en SF Symbols
        case .zebra: .symbol(["sun.max.trianglebadge.exclamationmark"])
        }
    }
}

/// Filas de la hoja de ajustes más allá de las tres del documento (decisión del autor, 18/12/2026): la hoja se desplaza
/// en vertical y cada opción nueva repite la receta de su columna, filas más abajo. Todo sale de la geometría del
/// documento: el paso entre filas y la ventana visible.
nonisolated enum SettingsSheetLayout {
    /// Opciones que dibuja el documento (3 × 3); las siguientes reutilizan sus recetas.
    static let documentOptionCount = 9
    static let columns = 3

    /// Receta del documento con la que se dibuja la opción `index`.
    static func recipeIndex(of index: Int) -> Int { index % documentOptionCount }

    /// Distancia en puntos de diseño entre la opción `index` y su receta (hacia abajo).
    static func rowShift(of index: Int) -> CGFloat {
        CGFloat(index / documentOptionCount * (documentOptionCount / columns)) * rowPitch
    }

    /// Distancia entre filas: de centro a centro de los círculos de la primera columna.
    static var rowPitch: CGFloat {
        circle(SettingsSheetStyleSheet.options[columns]).midY - circle(SettingsSheetStyleSheet.options[0]).midY
    }

    /// Zona en la que se ven las opciones: las tres filas del documento más medio hueco entre filas por arriba y por
    /// abajo. Fuera de ella las opciones se recortan, así que en reposo la hoja es la del documento.
    static var viewport: CGRect {
        let options = SettingsSheetStyleSheet.options
        let firstRow = options.prefix(columns)
        let lastRow = options.suffix(columns)
        let firstTop = firstRow.map { circle($0).minY }.min() ?? 0
        let firstBottom = firstRow.map { CameraShapes[$0.label.shape].bounds.maxY }.max() ?? 0
        let lastBottom = lastRow.map { CameraShapes[$0.label.shape].bounds.maxY }.max() ?? 0
        let halfGap = (firstTop + rowPitch - firstBottom) / 2
        let panel = CameraShapes[SettingsSheetStyleSheet.panel.shape].bounds
        return CGRect(x: panel.minX, y: firstTop - halfGap, width: panel.width, height: lastBottom - firstTop + 2 * halfGap)
    }

    /// Desplazamiento máximo, en puntos de diseño, para ver la última fila de `optionCount` opciones.
    static func maximumScroll(optionCount: Int) -> CGFloat {
        let rows = (optionCount + columns - 1) / columns
        return CGFloat(max(rows - documentOptionCount / columns, 0)) * rowPitch
    }

    /// Círculo y nombre de la opción `index` en la hoja abierta, con el desplazamiento `scroll`.
    static func frame(of index: Int, scroll: CGFloat) -> CGRect {
        let recipe = SettingsSheetStyleSheet.options[recipeIndex(of: index)]
        return circle(recipe).union(CameraShapes[recipe.label.shape].bounds)
            .offsetBy(dx: 0, dy: rowShift(of: index) - scroll)
    }

    /// Indicador de desplazamiento para `optionCount` opciones desplazadas `scroll` puntos: largo proporcional a la parte
    /// visible y posición según el desplazamiento, en el borde derecho de la hoja. `nil` si todas caben sin desplazar.
    static func scrollIndicator(optionCount: Int, scroll: CGFloat) -> CGRect? {
        let maximum = maximumScroll(optionCount: optionCount)
        guard maximum > 0 else { return nil }
        let tokens = CameraMotionTokens.self
        let panel = CameraShapes[SettingsSheetStyleSheet.panel.shape].bounds
        let track = viewport.insetBy(dx: 0, dy: tokens.settingsScrollIndicatorInset)
        let length = max(track.height * viewport.height / (viewport.height + maximum), tokens.settingsScrollIndicatorMinimumLength)
        let progress = min(max(scroll / maximum, 0), 1)
        return CGRect(x: panel.maxX - tokens.settingsScrollIndicatorInset - tokens.settingsScrollIndicatorWidth,
                      y: track.minY + (track.height - length) * progress,
                      width: tokens.settingsScrollIndicatorWidth, height: length)
    }

    private static func circle(_ recipe: SettingsOptionRecipe) -> CGRect { CameraShapes[recipe.circle.shape].bounds }
}
