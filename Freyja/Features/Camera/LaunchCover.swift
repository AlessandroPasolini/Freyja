import SwiftUI
import UIKit

/// Respuesta al permiso de cámara, el único sin el que la app no puede funcionar.
enum CameraAccess: Equatable {
    case pending
    case granted
    case denied
}

/// Cortina negra del arranque. Tapa la pantalla entera hasta que hay permiso de cámara y entonces sale de lado. Sin
/// permiso se queda y explica qué falta, con un enlace a Ajustes. Sigue `NoCamera.pxd` (diseño v2): al arrancar se
/// piden cámara, micrófono y galería, pero solo la cámara es imprescindible; la ubicación, al activarla.
struct LaunchCover: View {
    let access: CameraAccess

    private static let optionalPermissions: [LocalizedStringResource] = ["Micrófono", "Galería", "Ubicación (metadatos)"]

    var body: some View {
        ZStack {
            Color.black
            if access == .denied {
                VStack(spacing: 24) {
                    Text("Freyja necesita la cámara")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Opcionalmente:")
                            .font(.subheadline)
                        ForEach(Self.optionalPermissions, id: \.key) { permission in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(verbatim: "•")
                                Text(permission)
                            }
                            .font(.footnote)
                            .padding(.leading, 12)
                        }
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        Text("Abrir Ajustes")
                            .font(.title3)
                            .foregroundStyle(.gray)
                            .frame(maxWidth: .infinity, minHeight: CameraControl.minimumHitSize)
                            .background {
                                Capsule()
                                    .fill(.white)
                                    .shadow(color: .white.opacity(0.6), radius: 12)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("camera.openSettings")
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 48)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("camera.launchCover")
    }
}
