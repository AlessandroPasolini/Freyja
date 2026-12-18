// GENERADO por Tools/design-import/generate.py desde Design/Ajustes.pxd. No editar: regenerar.
// Popover «Ajustes de captura» en puntos del documento, relativos a la esquina superior izquierda del globo (y hacia abajo).
import CoreGraphics

nonisolated enum CaptureSettingsStyleSheet {
    static let balloon = CaptureSettingsBalloonToken(
        size: CGSize(width: 864, height: 864),
        cornerRadius: 45.625,
        centerGray: 1,
        edgeGray: 0.922702,
        tailGray: 0.921828,
        fillOpacity: 0.749882,
        tailPathData: "M 93.9961 864 C 106.8285 863.9999 120.5461 865.9384 129.5 874 C 154.4895 896.4991 172.1782 934.5008 191 934.5 C 210.1899 934.4992 225.8806 895.0002 252.5 874 C 261.9998 866.5055 275.1627 864.0008 288 864 C 288.1617 864 93.7485 864 93.9961 864 Z",
        tailTip: CGPoint(x: 191, y: 934.5),
        tailBaseWidth: 194.0039,
        haloOpacity: 0.35442,
        haloSigma: 42
    )

    static let title = PopoverTextToken(
        frame: CGRect(x: 68, y: 45, width: 617.5, height: 104),
        size: 63,
        weight: .bold,
        tracking: -2,
        gray: 0.126425,
        opacity: 0.795714,
        alignment: .leading
    )

    /// Formato, contenedor y opción extra, de arriba abajo.
    static let rows: [CaptureSettingsRowToken] = [
        CaptureSettingsRowToken(
            label: PopoverTextToken(
                frame: CGRect(x: 98, y: 193.5, width: 617.5, height: 99),
                size: 48,
                weight: .semibold,
                tracking: -2,
                gray: 0.329412,
                opacity: 0.795223,
                alignment: .leading
            ),
            value: PopoverTextToken(
                frame: CGRect(x: 561, y: 193.5, width: 105.5, height: 99),
                size: 48,
                weight: .medium,
                tracking: -2,
                gray: 0.329412,
                opacity: 0.597455,
                alignment: .trailing
            ),
            chevron: CGRect(x: 742.3753, y: 237.199, width: 19.5242, height: 11.3532),
            chevronGray: 0.329412
        ),
        CaptureSettingsRowToken(
            label: PopoverTextToken(
                frame: CGRect(x: 98, y: 326, width: 617.5, height: 99),
                size: 48,
                weight: .semibold,
                tracking: -2,
                gray: 0.329412,
                opacity: 0.795223,
                alignment: .leading
            ),
            value: PopoverTextToken(
                frame: CGRect(x: 561, y: 326, width: 105.5, height: 99),
                size: 48,
                weight: .medium,
                tracking: -2,
                gray: 0.329412,
                opacity: 0.597455,
                alignment: .trailing
            ),
            chevron: CGRect(x: 742.3753, y: 369.699, width: 19.5242, height: 11.3532),
            chevronGray: 0.329412
        ),
        CaptureSettingsRowToken(
            label: PopoverTextToken(
                frame: CGRect(x: 98, y: 458.5, width: 617.5, height: 99),
                size: 48,
                weight: .semibold,
                tracking: -2,
                gray: 0.329412,
                opacity: 0.795223,
                alignment: .leading
            ),
            value: PopoverTextToken(
                frame: CGRect(x: 561, y: 458.5, width: 105.5, height: 99),
                size: 48,
                weight: .medium,
                tracking: -2,
                gray: 0.329412,
                opacity: 0.597455,
                alignment: .trailing
            ),
            chevron: CGRect(x: 742.3753, y: 502.199, width: 19.5242, height: 11.3532),
            chevronGray: 0.329412
        )
    ]

    static let compression = CaptureSettingsSliderToken(
        title: PopoverTextToken(
            frame: CGRect(x: 75.5, y: 596, width: 617.5, height: 99),
            size: 48,
            weight: .bold,
            tracking: -2,
            gray: 0.12549,
            opacity: 0.795223,
            alignment: .leading
        ),
        value: PopoverTextToken(
            frame: CGRect(x: 644.5, y: 658, width: 121.5, height: 160.5),
            size: 48,
            weight: .medium,
            tracking: -2,
            gray: 0.329412,
            opacity: 0.597455,
            alignment: .trailing
        ),
        track: CGRect(x: 96, y: 732.8308, width: 512.7701, height: 18.1606),
        trackCornerRadius: 9.0803,
        trackGray: 1,
        fillGray: 0.692348,
        thumbSize: CGSize(width: 56.6184, height: 44.8674),
        thumbCornerRadius: 21.3654,
        thumbGray: 1,
        tickFractions: [0.054687, 0.153646, 0.252604, 0.351563, 0.450521, 0.549479, 0.648437, 0.747396, 0.846354, 0.945313],
        tickCenterY: 781.0055,
        tickDiameter: 6.9438,
        tickGray: 1,
        tickOpacity: 0.553527,
        disabledOpacity: 0.149241
    )
}
