import CoreLocation
import Foundation

/// Ubicación para los metadatos de las fotos y los vídeos. Está apagada por omisión: no pide permiso ni localiza hasta
/// que se activa «Ubicación» en los ajustes de captura. El gestor vive en el hilo principal; la última ubicación se lee
/// desde las colas de la cámara al guardar, con un cerrojo.
final class LocationTagger: NSObject, CLLocationManagerDelegate {
    private var manager: CLLocationManager?
    private var isEnabled = false
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var storedLocation: CLLocation?

    /// `nonisolated`: la cámara, que no está aislada en el hilo principal, lo crea en su propio arranque.
    nonisolated override init() {
        super.init()
    }

    /// Activar pide el permiso «al usar la app» la primera vez; desactivar deja de localizar y olvida la última ubicación.
    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        guard enabled else {
            manager?.stopUpdatingLocation()
            store(nil)
            return
        }
        let manager = self.manager ?? CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        self.manager = manager
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            startIfAuthorized()
        }
    }

    /// La última ubicación conocida, o `nil` si está apagada o sin permiso.
    nonisolated var currentLocation: CLLocation? {
        lock.withLock { storedLocation }
    }

    private func startIfAuthorized() {
        guard isEnabled, let manager else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: manager.startUpdatingLocation()
        default: store(nil)
        }
    }

    private nonisolated func store(_ location: CLLocation?) {
        lock.withLock { storedLocation = location }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.startIfAuthorized() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let location = locations.last { store(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}
}
