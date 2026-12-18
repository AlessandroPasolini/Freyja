// GENERADO por Tools/design-import/generate.py desde Design/Cámara copia.pxd y Design/CámaraMenú.pxd. No editar: regenerar.
// Hoja de ajustes de CámaraMenú.pxd, pasada al lienzo de la app (el documento está a 1.4×).
import CoreGraphics

nonisolated enum SettingsSheetStyleSheet {
    /// Equivalente medido del panel: gris = desplazamiento + ganancia · luminancia de lo que hay debajo.
    static let panel = SettingsPanelRecipe(
        shape: .settingsSheet,
        columns: 3,
        rows: 4,
        offset: [
            0.143273, 0.158624, 0.143793,
            0.115679, 0.112107, 0.12423,
            0.059023, 0.063668, 0.069405,
            0.067156, 0.068369, 0.064099
        ],
        gain: [
            0.038855, 0.022207, 0.040777,
            0.042814, 0.050049, 0.035287,
            0.052758, 0.0737, 0.060012,
            0.05546, 0.038295, 0.047019
        ]
    )

    static let grabber = StyledLayerToken(
        shape: .settingsGrabber,
        color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
        blend: .screen,
        opacity: 0.602845,
        effects: [
            .bloom(sigma: 7.142857, intensity: 0.700047)
        ],
        shadows: []
    )

    /// En orden de lectura, de arriba abajo y de izquierda a derecha.
    static let options: [SettingsOptionRecipe] = [
        SettingsOptionRecipe(
            circle: StyledLayerToken(
                shape: .settingsOption0Circle,
                color: RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.571429, intensity: 0.600675),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            glyph: StyledLayerToken(
                shape: .settingsOption0Glyph,
                color: RGBA(red: 0.957341, green: 0.941837, blue: 0.941516, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 7.142857, intensity: 0.5)
                ],
                shadows: [
                    ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.785714)
                ]
            ),
            label: StyledLayerToken(
                shape: .settingsOption0Label,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 8.928571, intensity: 0.501322)
                ],
                shadows: []
            )
        ),
        SettingsOptionRecipe(
            circle: StyledLayerToken(
                shape: .settingsOption1Circle,
                color: RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.571429, intensity: 0.600675),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            glyph: StyledLayerToken(
                shape: .settingsOption1Glyph,
                color: RGBA(red: 0.957341, green: 0.941837, blue: 0.941516, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 7.142857, intensity: 0.5)
                ],
                shadows: [
                    ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.785714)
                ]
            ),
            label: StyledLayerToken(
                shape: .settingsOption1Label,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 8.928571, intensity: 0.501322)
                ],
                shadows: []
            )
        ),
        SettingsOptionRecipe(
            circle: StyledLayerToken(
                shape: .settingsOption2Circle,
                color: RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.571429, intensity: 0.600675),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            glyph: StyledLayerToken(
                shape: .settingsOption2Glyph,
                color: RGBA(red: 0.957341, green: 0.941837, blue: 0.941516, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 7.142857, intensity: 0.5)
                ],
                shadows: [
                    ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.785714)
                ]
            ),
            label: StyledLayerToken(
                shape: .settingsOption2Label,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 8.928571, intensity: 0.501322)
                ],
                shadows: []
            )
        ),
        SettingsOptionRecipe(
            circle: StyledLayerToken(
                shape: .settingsOption3Circle,
                color: RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.571429, intensity: 0.600675),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            glyph: StyledLayerToken(
                shape: .settingsOption3Glyph,
                color: RGBA(red: 0.957341, green: 0.941837, blue: 0.941516, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 7.142857, intensity: 0.5)
                ],
                shadows: [
                    ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.785714)
                ]
            ),
            label: StyledLayerToken(
                shape: .settingsOption3Label,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 8.928571, intensity: 0.501322)
                ],
                shadows: []
            )
        ),
        SettingsOptionRecipe(
            circle: StyledLayerToken(
                shape: .settingsOption4Circle,
                color: RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.571429, intensity: 0.600675),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            glyph: StyledLayerToken(
                shape: .settingsOption4Glyph,
                color: RGBA(red: 0.957341, green: 0.941837, blue: 0.941516, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 7.142857, intensity: 0.5)
                ],
                shadows: [
                    ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.785714)
                ]
            ),
            label: StyledLayerToken(
                shape: .settingsOption4Label,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 8.928571, intensity: 0.501322)
                ],
                shadows: []
            )
        ),
        SettingsOptionRecipe(
            circle: StyledLayerToken(
                shape: .settingsOption5Circle,
                color: RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.571429, intensity: 0.600675),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            glyph: StyledLayerToken(
                shape: .settingsOption5Glyph,
                color: RGBA(red: 0.957341, green: 0.941837, blue: 0.941516, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 7.142857, intensity: 0.5)
                ],
                shadows: [
                    ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.785714)
                ]
            ),
            label: StyledLayerToken(
                shape: .settingsOption5Label,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 8.928571, intensity: 0.501322)
                ],
                shadows: []
            )
        ),
        SettingsOptionRecipe(
            circle: StyledLayerToken(
                shape: .settingsOption6Circle,
                color: RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.571429, intensity: 0.600675),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            glyph: StyledLayerToken(
                shape: .settingsOption6Glyph,
                color: RGBA(red: 0.957341, green: 0.941837, blue: 0.941516, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 7.142857, intensity: 0.5)
                ],
                shadows: [
                    ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.785714)
                ]
            ),
            label: StyledLayerToken(
                shape: .settingsOption6Label,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 8.928571, intensity: 0.501322)
                ],
                shadows: []
            )
        ),
        SettingsOptionRecipe(
            circle: StyledLayerToken(
                shape: .settingsOption7Circle,
                color: RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.571429, intensity: 0.600675),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            glyph: StyledLayerToken(
                shape: .settingsOption7Glyph,
                color: RGBA(red: 0.957341, green: 0.941837, blue: 0.941516, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 7.142857, intensity: 0.5)
                ],
                shadows: [
                    ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.785714)
                ]
            ),
            label: StyledLayerToken(
                shape: .settingsOption7Label,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 8.928571, intensity: 0.501322)
                ],
                shadows: []
            )
        ),
        SettingsOptionRecipe(
            circle: StyledLayerToken(
                shape: .settingsOption8Circle,
                color: RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.571429, intensity: 0.600675),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            glyph: StyledLayerToken(
                shape: .settingsOption8Glyph,
                color: RGBA(red: 0.957341, green: 0.941837, blue: 0.941516, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 7.142857, intensity: 0.5)
                ],
                shadows: [
                    ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.785714)
                ]
            ),
            label: StyledLayerToken(
                shape: .settingsOption8Label,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [
                    .bloom(sigma: 8.928571, intensity: 0.501322)
                ],
                shadows: []
            )
        )
    ]
}
