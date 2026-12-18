import Foundation

/// Perfiles del segmentado de la hoja de ajustes (diseño v2, Menu): guardan cada uno sus ajustes (paneles de parámetro e
/// interruptores) y no dependen de Foto/Vídeo. Los nombres son provisionales, como en el diseño.
nonisolated enum CaptureProfile: Int, CaseIterable, Sendable {
    case photo, cinema, press

    var title: String {
        switch self {
        case .photo: String(localized: "Photo")
        case .cinema: String(localized: "Cinema")
        case .press: String(localized: "Press")
        }
    }
}

/// Lo que guarda un perfil.
nonisolated struct CaptureProfileSettings: Equatable, Sendable {
    var parameters = ParameterPanels()
    var settingsOptionsOn = SettingsSheetOption.allCases.map(\.isOnByDefault)
}
