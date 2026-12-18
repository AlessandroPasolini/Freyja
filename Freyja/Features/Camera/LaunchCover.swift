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

    private typealias Style = DesignV2StyleSheet.NoCamera

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / CameraStyleSheet.canvasSize.width
            ZStack(alignment: .topLeading) {
                Color.black
                if access == .denied {
                    deniedMessage(scale: scale)
                        .bloom(Style.bloom, scale: scale)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("camera.launchCover")
    }

    /// Título, permisos opcionales y botón, con la caja, los cuerpos y los grises del documento. El documento guarda los
    /// tres tramos del texto en una sola caja: el título va centrado y la lista, alineada a su izquierda.
    private func deniedMessage(scale: CGFloat) -> some View {
        let runs = Style.titleRuns
        let box = Style.title.frame
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: runs.sizes[1] * scale) {
                Text("Freyja necesita la cámara")
                    .font(.system(size: runs.sizes[0] * scale, weight: Style.title.weight.fontWeight))
                    .foregroundStyle(Color(.sRGB, white: runs.grays[0]))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Opcionalmente:")
                        .font(.system(size: runs.sizes[1] * scale))
                    ForEach(Self.optionalPermissions, id: \.key) { permission in
                        HStack(alignment: .firstTextBaseline, spacing: runs.sizes[2] * scale / 3) {
                            Text(verbatim: "•")
                            Text(permission)
                        }
                        .font(.system(size: runs.sizes[2] * scale))
                        .padding(.leading, runs.sizes[2] * scale * 0.75)
                    }
                }
                .foregroundStyle(Color(.sRGB, white: runs.grays[1]))
                .accessibilityElement(children: .combine)
            }
            .frame(width: box.width * scale, alignment: .topLeading)
            .offset(x: box.minX * scale, y: box.minY * scale)
            openSettingsButton(scale: scale)
        }
    }

    private func openSettingsButton(scale: CGFloat) -> some View {
        let shape = Style.button
        let label = Style.buttonLabel
        return Button {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        } label: {
            Text("Abrir Ajustes")
                .font(.system(size: label.size * scale, weight: label.weight.fontWeight))
                .foregroundStyle(Color(.sRGB, white: label.gray, opacity: label.opacity))
                .frame(width: shape.frame.width * scale, height: max(shape.frame.height * scale, CameraControl.minimumHitSize))
                .background {
                    shape.roundedRectangle(scale: scale)
                        .fill(Color(designRGBA: shape.color).opacity(shape.opacity))
                }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("camera.openSettings")
        .position(x: shape.frame.midX * scale, y: shape.frame.midY * scale)
    }
}

private extension View {
    /// «Bloom» de Pixelmator: encima, una copia desenfocada que se suma a la luz. Por eso el texto negro del botón se ve
    /// gris en el documento.
    func bloom(_ token: DesignV2Bloom, scale: CGFloat) -> some View {
        overlay {
            self
                .blur(radius: token.radius * scale)
                .opacity(token.intensity)
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
