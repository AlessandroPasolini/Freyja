import Foundation

/// Formato del archivo de las fotos. Por ahora solo cambia lo que muestra el popover: la captura aún no lo usa.
nonisolated enum CaptureFileFormat: String, CaseIterable, Sendable {
    case raw, heif, jpeg

    /// Siglas: iguales en todos los idiomas.
    var displayName: String {
        switch self {
        case .raw: "RAW"
        case .heif: "HEIF"
        case .jpeg: "JPEG"
        }
    }

    /// RAW se guarda sin compresión con pérdida: el control de compresión se apaga, como en Ajustes.pxd.
    var allowsCompression: Bool { self != .raw }

    /// Opciones que solo tienen sentido con este formato (diseño v2, Formats, A5). La fila «Opción extra» del globo
    /// las muestra; sin ninguna, la fila queda sin efecto y la sección de abajo se apaga.
    var extraOptions: [CaptureExtraOption] { allowsCompression ? [.compression] : [] }
}

/// Opción propia de un formato, que se ajusta con el control de la parte baja del globo.
nonisolated enum CaptureExtraOption: String, CaseIterable, Sendable {
    case compression

    var title: LocalizedStringResource {
        switch self {
        case .compression: "Compresión"
        }
    }
}

/// Contenedor del archivo. Marcador de posición, como el formato.
nonisolated enum CaptureContainer: String, CaseIterable, Sendable {
    case dng, heic, jpeg

    var displayName: String {
        switch self {
        case .dng: "DNG"
        case .heic: "HEIC"
        case .jpeg: "JPEG"
        }
    }
}

/// Lo que se elige en el popover «Ajustes de captura».
nonisolated struct CaptureSettings: Equatable, Sendable {
    var format = CaptureFileFormat.heif
    var container = CaptureContainer.heic
    /// Calidad de la compresión en [0, 1]; el documento muestra 86 %.
    var compression = 0.86
    /// Ubicación en los metadatos. Apagada por omisión: el permiso de ubicación solo se pide al activarla.
    var tagsLocation = false
}
