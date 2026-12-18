import CoreGraphics
import Foundation

/// Cómo se decide el tiempo de exposición. Por ahora solo cambia el panel de obturación: la captura aún no lo usa.
nonisolated enum ShutterMode: String, CaseIterable, Sendable {
    /// La cámara elige el tiempo.
    case automatic
    /// El tiempo elegido en la escala.
    case manual
    /// El obturador queda abierto mientras se mantiene pulsado; solo en foto.
    case bulb
}

/// En vídeo la escala del panel puede expresar la obturación como tiempo o como ángulo.
nonisolated enum ShutterScale: String, CaseIterable, Sendable {
    case speed, angle
}

/// Tiempos de exposición, de más rápido a más lento, en pasos completos.
nonisolated enum ShutterSpeeds {
    /// En segundos. Por debajo de 1 s se escriben como fracción; desde 1 s, en segundos.
    static let all: [Double] = [
        1.0 / 8000, 1.0 / 4000, 1.0 / 2000, 1.0 / 1000, 1.0 / 500, 1.0 / 250, 1.0 / 125, 1.0 / 60, 1.0 / 30, 1.0 / 15,
        1.0 / 8, 1.0 / 4, 1.0 / 2, 1, 2, 4, 8, 15, 30,
    ]
    /// 1/125: el tiempo de partida y el que marca el punto de la escala.
    static let defaultIndex = 6

    /// «1/125», «1/2», «2″»: siglas fotográficas, iguales en todos los idiomas.
    static func text(_ seconds: Double) -> String {
        if seconds < 1 { return "1/\(Int((1 / seconds).rounded()))" }
        return "\(Int(seconds.rounded()))″"
    }

    /// Para VoiceOver: «1/125 de segundo», «2 segundos».
    static func spokenText(_ seconds: Double) -> String {
        if seconds < 1 {
            let denominator = Int((1 / seconds).rounded())
            return String(localized: "1/\(denominator) de segundo")
        }
        let count = Int(seconds.rounded())
        return String(localized: "\(count) segundos")
    }
}

/// Ángulos de obturación del modo vídeo, de más cerrado a más abierto. 180° es la regla del cine (tiempo = 1 / (2 · fps));
/// 172,8° evita el parpadeo de la luz a 50 Hz grabando a 24 fps.
nonisolated enum ShutterAngles {
    static let all: [Double] = [11.25, 22.5, 45, 90, 144, 172.8, 180, 270, 360]
    /// 180°.
    static let defaultIndex = 6

    /// «180°», «172,8°» según el idioma.
    static func text(_ degrees: Double) -> String {
        "\(degrees.formatted(.number.precision(.fractionLength(0...2))))°"
    }

    static func spokenText(_ degrees: Double) -> String {
        let number = degrees.formatted(.number.precision(.fractionLength(0...2)))
        return String(localized: "\(number) grados")
    }
}
