import SwiftUI

/// El segmentado del diseño v2 (Menu y Config): carril negro translúcido, la opción elegida sobre una cápsula blanca con
/// el texto en negro y las demás en blanco. Los huecos se reparten el carril a partes iguales.
struct DesignSegmentedControl: View {
    struct Segment: Identifiable {
        let id: Int
        let title: String
        let accessibilityLabel: String
        let isSelected: Bool
    }

    let segments: [Segment]
    let track: DesignV2Shape
    let selection: DesignV2Shape
    let selectedLabel: DesignV2Glyph
    let unselectedLabel: DesignV2Glyph
    /// Puntos de vista por punto de diseño.
    let scale: CGFloat
    let identifierPrefix: String
    let onSelect: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let inset = selection.frame.minX - track.frame.minX
        let slotWidth = (track.frame.width - 2 * inset) / CGFloat(max(segments.count, 1))
        let fontSize = DesignTextMetrics.fontSize(glyphHeight: selectedLabel.frame.height, sample: "Photo", weight: .semibold)
        HStack(spacing: 0) {
            ForEach(segments) { segment in
                Button { onSelect(segment.id) } label: {
                    Text(verbatim: segment.title)
                        .font(.system(size: fontSize * scale, weight: .semibold))
                        .foregroundStyle(segment.isSelected ? Color(designRGBA: selectedLabel.color).opacity(selectedLabel.opacity)
                                                            : Color(designRGBA: unselectedLabel.color).opacity(unselectedLabel.opacity))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: slotWidth * scale, height: selection.frame.height * scale)
                        .background {
                            if segment.isSelected {
                                selection.roundedRectangle(scale: scale)
                                    .fill(Color(designRGBA: selection.color).opacity(selection.opacity))
                                    .transition(.opacity)
                            }
                        }
                        .frame(height: max(selection.frame.height * scale, CameraControl.minimumHitSize))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: segment.accessibilityLabel))
                .accessibilityAddTraits(segment.isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("camera.\(identifierPrefix)\(segment.id)")
                .transition(reduceMotion ? .opacity : .push(from: .trailing))
            }
        }
        .padding(.horizontal, inset * scale)
        .frame(width: track.frame.width * scale, height: track.frame.height * scale)
        .background(track.roundedRectangle(scale: scale).fill(Color(designRGBA: track.color).opacity(track.opacity)))
        .animation(reduceMotion ? nil : .motion(CameraMotionTokens.optionToggle), value: segments.map(\.isSelected))
    }
}

extension DesignV2Shape {
    /// La forma del documento en puntos de vista, con esquina continua si el documento la usa.
    func roundedRectangle(scale: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius * scale, style: isContinuous ? .continuous : .circular)
    }
}
