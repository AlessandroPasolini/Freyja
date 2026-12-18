import CoreGraphics

// Tipos de los tokens del diseño v2 (`DesignV2StyleSheet`, generado desde Design/v2/). Todas las longitudes están en
// puntos de diseño del lienzo de la pantalla principal (720 × 1560), con origen arriba a la izquierda.

/// Forma rellena: marco, radio de esquina (medio lado corto en círculos y cápsulas), color y opacidad final.
nonisolated struct DesignV2Shape: Sendable, Equatable {
    let frame: CGRect
    let cornerRadius: CGFloat
    /// Esquina continua (superelipse), como `RoundedRectangle(style: .continuous)`.
    let isContinuous: Bool
    let color: RGBA
    let opacity: Double
}

/// Texto o símbolo que el documento guarda como trazado: solo interesan su caja y su color.
nonisolated struct DesignV2Glyph: Sendable, Equatable {
    let frame: CGRect
    let color: RGBA
    let opacity: Double
}

/// Texto editable del documento. El contenido vive en Swift (se traduce); de aquí salen caja, tamaño, peso y color.
nonisolated struct DesignV2Text: Sendable, Equatable {
    let frame: CGRect
    let size: CGFloat
    let weight: GlyphWeight
    let gray: Double
    let opacity: Double
}

/// Marcas verticales de una escala: centros en x, borde superior, alto y trazo.
nonisolated struct DesignV2Ticks: Sendable, Equatable {
    let centersX: [CGFloat]
    let top: CGFloat
    let height: CGFloat
    let strokeColor: RGBA
    let strokeWidth: CGFloat

    /// Separación media entre marcas.
    var spacing: CGFloat {
        guard let first = centersX.first, let last = centersX.last, centersX.count > 1 else { return 0 }
        // Las del centro dejan un hueco para la marca fija: se cuentan los pasos reales, no los huecos
        let steps = zip(centersX, centersX.dropFirst()).map { $1 - $0 }
        return steps.min() ?? (last - first) / CGFloat(centersX.count - 1)
    }
}

/// Tramos de estilo de un texto con varias partes (título, subtítulo, lista), en el orden del documento: tamaño en
/// puntos de diseño y gris de cada uno.
nonisolated struct DesignV2TextRuns: Sendable, Equatable {
    let sizes: [CGFloat]
    let grays: [Double]
}

/// Efecto «Bloom» de Pixelmator: la capa más una copia desenfocada que la aclara. Radio en puntos de diseño.
nonisolated struct DesignV2Bloom: Sendable, Equatable {
    let radius: CGFloat
    let intensity: Double
}
