import Foundation

/// Lo que se elige en el panel de obturación. Por ahora la captura no lo lee.
nonisolated struct ShutterSettings: Equatable, Sendable {
    var mode = ShutterMode.automatic
    /// Índice en `ShutterSpeeds.all`; se conserva en Auto y Bulb para volver al mismo tiempo.
    var speedIndex = ShutterSpeeds.defaultIndex
    /// Índice en `ShutterAngles.all` (solo vídeo).
    var angleIndex = ShutterAngles.defaultIndex
    /// En vídeo, si la escala muestra tiempos o ángulos.
    var videoScale = ShutterScale.speed
    /// Bloqueado, el panel no cambia nada salvo el propio candado.
    var isLocked = false

    var speed: Double { ShutterSpeeds.all[speedIndex] }
    var angle: Double { ShutterAngles.all[angleIndex] }
}
