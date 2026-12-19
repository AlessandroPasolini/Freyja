import SwiftUI
import UIKit

/// Pantalla de cámara: réplica del .pxd sobre la cámara en vivo, con la última foto (de la fototeca o de Freyja) en la galería, controles pulsables,
/// selector Foto/Vídeo sobre la píldora de cristal y zoom con pellizco. La interfaz es vertical; los iconos giran con el teléfono.
struct CameraScreen: View {
    var backgroundKind: BackgroundSourceKind = .camera

    @State private var cameraFeed = CameraFeedSource()
    @State private var libraryThumbnail = PhotoLibraryThumbnailSource()
    @State private var model = CameraInteractionModel()
    /// La cortina vive lo que vive el proceso: tapa la pantalla al arrancar, no al volver de otra app.
    @State private var cameraAccess = CameraAccess.pending
    @State private var isLaunchCoverShown = true
    @State private var launchCoverExitEdge: Edge = Bool.random() ? .leading : .trailing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            cameraInterface
                .accessibilityHidden(isLaunchCoverShown)
            if isLaunchCoverShown {
                LaunchCover(access: cameraAccess)
                    .transition(reduceMotion ? .opacity : .move(edge: launchCoverExitEdge))
                    .zIndex(1)
            }
        }
        .onAppear {
            model.reduceMotion = reduceMotion
            guard backgroundKind == .camera else {
                // Sin cámara (simulador, pruebas de interfaz) no hay permiso que esperar
                cameraAccess = .granted
                revealCamera()
                return
            }
            model.capture = cameraFeed
            let thumbnail = libraryThumbnail
            cameraFeed.onPhotoCaptured { data in thumbnail.showCapturedPhoto(data) }
            cameraFeed.start(cameraAccess: { granted in
                cameraAccess = granted ? .granted : .denied
                // La fototeca se pide la última, cuando ya se contestaron la cámara y el micrófono: los diálogos no se tapan
                libraryThumbnail.start()
                if granted { revealCamera() }
            }, lensLayout: { layout in model.setLensLayout(layout) })
        }
    }

    /// La cortina sale hacia un lado; con «Reducir movimiento», por fundido.
    private func revealCamera() {
        withAnimation(.motion(CameraMotionTokens.launchCoverReveal)) { isLaunchCoverShown = false }
    }

    private var cameraInterface: some View {
        // El lienzo ignora el área segura; el lector de fuera la mide para lo que debe quedar por debajo de la isla
        GeometryReader { safeArea in
            GeometryReader { proxy in
                let canvas = CameraStyleSheet.canvasSize
                let scale = proxy.size.width / canvas.width
                ZStack(alignment: .topLeading) {
                    MetalCompositeView(
                        source: backgroundKind == .camera ? cameraFeed : nil,
                        galleryPhotoSource: backgroundKind == .camera ? libraryThumbnail : nil,
                        stateProvider: model
                    )
                    .accessibilityHidden(true)
                    CameraControlsOverlay(model: model, scale: scale, safeAreaTop: safeArea.safeAreaInsets.top)
                }
                .frame(width: proxy.size.width, height: canvas.height * scale)
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .ignoresSafeArea()
        }
        .background(Color.black)
        .statusBarHidden()
        .onChange(of: reduceMotion) { _, newValue in model.reduceMotion = newValue }
        .task { await followDeviceOrientation() }
        .onDisappear {
            model.stopRecordingIfNeeded()
            cameraFeed.stop()
            libraryThumbnail.stop()
        }
    }

    private func followDeviceOrientation() async {
        let device = UIDevice.current
        device.beginGeneratingDeviceOrientationNotifications()
        defer { device.endGeneratingDeviceOrientationNotifications() }
        applyOrientation(device.orientation)
        for await _ in NotificationCenter.default.notifications(named: UIDevice.orientationDidChangeNotification) {
            applyOrientation(device.orientation)
        }
    }

    /// Solo cuentan las tres orientaciones que usa una cámara; boca arriba, boca abajo y del revés conservan la anterior.
    private func applyOrientation(_ orientation: UIDeviceOrientation) {
        switch orientation {
        case .portrait: model.deviceRotated(toClockwiseDegrees: 0)
        // Parte superior del teléfono a la izquierda: el contenido gira un cuarto de vuelta en sentido horario
        case .landscapeLeft: model.deviceRotated(toClockwiseDegrees: 90)
        case .landscapeRight: model.deviceRotated(toClockwiseDegrees: -90)
        default: break
        }
    }
}

#Preview("Sin cámara") {
    CameraScreen(backgroundKind: .none)
}
