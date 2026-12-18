// GENERADO por Tools/design-import/generate.py desde Design/Cámara copia.pxd y Design/CámaraMenú.pxd. No editar: regenerar.
// Unidades: puntos de diseño sobre un lienzo de 720 × 1560, origen arriba-izquierda, y hacia abajo.
// Colores y efectos operan sobre sRGB codificado (gamma), igual que el documento de Pixelmator.
import CoreGraphics

nonisolated enum CameraStyleSheet {
    static let canvasSize = CGSize(width: 720, height: 1560)

    /// Colocación de la foto de la capa 68: más ancha que el lienzo, como en el documento.
    static let referencePhotoFrame = CGRect(x: -220.5, y: 0, width: 1041.5, height: 1560)

    static let frostedPanels = FrostedPanelsRecipe(
        sourceSigma: 8,
        sourceExposureEV: -1.2454490291,
        opaqueBlackShapes: [.frostedBarTop, .frostedBarBottom, .lensDialDome],
        clipShapes: [
            ClipShape(shape: .frostedBarTopClip, alpha: 0.601964),
            ClipShape(shape: .frostedBarBottomClip, alpha: 0.600491),
            ClipShape(shape: .lensDialDomeClip, alpha: 0.897188)
        ]
    )

    static let lensDialLight = LensDialLightRecipe(
        mask: .lensDialDomeLightMask,
        sigma: 6,
        exposureEV: 1.0945084951,
        spotlight: SpotlightToken(
            light: SIMD3<Double>(360, 1520.5305, 170.1418),
            target: SIMD3<Double>(360, -1500, 0),
            concentration: 1.6863,
            gain: 4.0291
        )
    )

    static let scrims: [ScrimRecipe] = [
        ScrimRecipe(mask: .scrimBottom, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.746473, opaqueEdge: .top, smoothness: 0.454),
        ScrimRecipe(mask: .scrimTop, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.783559, opaqueEdge: .bottom, smoothness: 0.454)
    ]

    static let shutter = ShutterRecipe(
        layers: [
            StyledLayerToken(
                shape: .shutterCore,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 1,
                effects: [],
                shadows: []
            ),
            StyledLayerToken(
                shape: .shutterSoftCore,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 0.899107,
                effects: [
                    .gaussianBlur(sigma: 6.1472)
                ],
                shadows: []
            ),
            StyledLayerToken(
                shape: .shutterBokehHalo,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 0.206786,
                effects: [
                    .bokehDisc(radius: 20.3208, ringAmount: 1, ringSize: 0.148591)
                ],
                shadows: []
            ),
            StyledLayerToken(
                shape: .shutterRim,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .normal,
                opacity: 0.595268,
                effects: [],
                shadows: []
            )
        ],
        clippedEffects: ClippedEffectsToken(
            clipShape: .shutterRim,
            effects: [
                .bloom(sigma: 35.7143, intensity: 1),
                .tiltShift(TiltShiftToken(kind: .radial, center: CGPoint(x: 360.1628, y: 1300.0762), focusSize: 64.4406, angle: 0.066184, transition: 0.60904, maxSigma: 3.7317))
            ]
        ),
        luminosityVeil: StyledLayerToken(
            shape: .shutterLuminosityVeil,
            color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
            blend: .luminosity,
            opacity: 0.277455,
            effects: [],
            shadows: []
        ),
        lightLeak: LightLeakToken(
            mask: .shutterLeakMask,
            center: CGPoint(x: 360, y: 1300),
            radiusStart: 48,
            radiusStep: 0.5,
            base: [
                SIMD3<Double>(0.99484, 0.99732, 0.99608),
                SIMD3<Double>(0.99467, 0.99748, 0.99608),
                SIMD3<Double>(0.9947, 0.99745, 0.99608),
                SIMD3<Double>(0.99471, 0.99746, 0.99608),
                SIMD3<Double>(0.99459, 0.9976, 0.99609),
                SIMD3<Double>(0.99467, 0.99761, 0.99613),
                SIMD3<Double>(0.9947, 0.99777, 0.99623),
                SIMD3<Double>(0.99505, 0.99806, 0.99655),
                SIMD3<Double>(0.99577, 0.99855, 0.99714),
                SIMD3<Double>(0.99676, 0.99949, 0.99811),
                SIMD3<Double>(0.99836, 1.00087, 0.9996),
                SIMD3<Double>(1.00051, 1.00299, 1.00173),
                SIMD3<Double>(1.0037, 1.00611, 1.00496),
                SIMD3<Double>(1.00775, 1.01055, 1.00927),
                SIMD3<Double>(1.0132, 1.01594, 1.01427),
                SIMD3<Double>(1.02037, 1.02277, 1.02125),
                SIMD3<Double>(1.02922, 1.03083, 1.02989),
                SIMD3<Double>(1.03925, 1.04025, 1.04138),
                SIMD3<Double>(1.05026, 1.05322, 1.05843),
                SIMD3<Double>(1.10261, 1.12118, 1.13484),
                SIMD3<Double>(1.21609, 1.24579, 1.26354),
                SIMD3<Double>(0.98567, 0.96787, 0.97996),
                SIMD3<Double>(0.80453, 0.74428, 0.74882),
                SIMD3<Double>(0.79799, 0.72227, 0.72222),
                SIMD3<Double>(0.78841, 0.7052, 0.70374),
                SIMD3<Double>(0.77733, 0.6883, 0.68728),
                SIMD3<Double>(0.76573, 0.67699, 0.67539),
                SIMD3<Double>(0.75132, 0.66288, 0.66203),
                SIMD3<Double>(0.74384, 0.65296, 0.65329),
                SIMD3<Double>(0.73254, 0.64136, 0.64357),
                SIMD3<Double>(0.72356, 0.63557, 0.63948),
                SIMD3<Double>(0.71869, 0.63226, 0.63735),
                SIMD3<Double>(0.70466, 0.63052, 0.6336),
                SIMD3<Double>(0.66144, 0.61317, 0.61326),
                SIMD3<Double>(0.89384, 0.86876, 0.85693)
            ],
            hotspot: [
                SIMD3<Double>(0.00371, -0.0037, 0),
                SIMD3<Double>(0.00398, -0.00395, 0.00002),
                SIMD3<Double>(0.00399, -0.00387, 0.00006),
                SIMD3<Double>(0.00409, -0.0038, 0.00015),
                SIMD3<Double>(0.00441, -0.00378, 0.00032),
                SIMD3<Double>(0.00468, -0.00345, 0.00063),
                SIMD3<Double>(0.00523, -0.00301, 0.00114),
                SIMD3<Double>(0.00586, -0.00226, 0.00186),
                SIMD3<Double>(0.00659, -0.0008, 0.003),
                SIMD3<Double>(0.00787, 0.00091, 0.00455),
                SIMD3<Double>(0.00939, 0.00299, 0.00643),
                SIMD3<Double>(0.0113, 0.00534, 0.00865),
                SIMD3<Double>(0.01345, 0.00805, 0.01106),
                SIMD3<Double>(0.01626, 0.01067, 0.01367),
                SIMD3<Double>(0.01885, 0.0135, 0.01704),
                SIMD3<Double>(0.02077, 0.01631, 0.01973),
                SIMD3<Double>(0.02207, 0.01983, 0.02219),
                SIMD3<Double>(0.02401, 0.02259, 0.02115),
                SIMD3<Double>(0.02786, 0.02092, 0.0104),
                SIMD3<Double>(-0.05305, -0.09781, -0.12775),
                SIMD3<Double>(-0.32665, -0.42934, -0.47615),
                SIMD3<Double>(-0.10703, -0.18212, -0.23099),
                SIMD3<Double>(0.10174, 0.06473, 0.01669),
                SIMD3<Double>(0.09738, 0.07122, 0.02754),
                SIMD3<Double>(0.09753, 0.07551, 0.03091),
                SIMD3<Double>(0.09723, 0.07773, 0.03228),
                SIMD3<Double>(0.09601, 0.07252, 0.02866),
                SIMD3<Double>(0.10241, 0.07452, 0.02948),
                SIMD3<Double>(0.0986, 0.0698, 0.02384),
                SIMD3<Double>(0.10231, 0.07178, 0.02278),
                SIMD3<Double>(0.10125, 0.06571, 0.01427),
                SIMD3<Double>(0.09648, 0.0595, 0.00777),
                SIMD3<Double>(0.10067, 0.05508, 0.01213),
                SIMD3<Double>(0.09726, 0.04606, 0.01456),
                SIMD3<Double>(0.05555, 0.00652, -0.00702)
            ],
            hotspotAngle: -0.87266463,
            hotspotKappa: 0.5
        )
    )

    static let glassControls: [GlassControlRecipe] = [
        GlassControlRecipe(name: .zoomPill, layers: [
            StyledLayerToken(
                shape: .glassPillBase,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.602411),
                    .tiltShift(TiltShiftToken(kind: .radial, center: CGPoint(x: 360, y: 1462.5), focusSize: 233.0589, angle: 0.00502, transition: 0.5, maxSigma: 6)),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            StyledLayerToken(
                shape: .glassPillHighlight,
                color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
                blend: .screen,
                opacity: 0.302634,
                effects: [
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 360, y: 1462.5), focusSize: 137.9495, angle: -0.863942, transition: 0.210563, maxSigma: 1.5104)),
                    .tiltShift(TiltShiftToken(kind: .radial, center: CGPoint(x: 360, y: 1462.5), focusSize: 269.9831, angle: 0.001347, transition: 0.5, maxSigma: 6)),
                    .exposure(ev: 0.25)
                ],
                shadows: []
            )
        ]),
        GlassControlRecipe(name: .buttonLeft, layers: [
            StyledLayerToken(
                shape: .glassButtonLeftBase,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.600675),
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 105, y: 1300), focusSize: 54.2974, angle: 1.046607, transition: 0.212674, maxSigma: 1.5)),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            StyledLayerToken(
                shape: .glassButtonLeftHighlight,
                color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
                blend: .screen,
                opacity: 0.303929,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.600675),
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 105, y: 1300), focusSize: 54.2974, angle: 1.046607, transition: 0.212674, maxSigma: 1.5)),
                    .exposure(ev: 0.25)
                ],
                shadows: []
            )
        ]),
        GlassControlRecipe(name: .buttonRight, layers: [
            StyledLayerToken(
                shape: .glassButtonRightBase,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.600675),
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 615, y: 1300), focusSize: 54.2974, angle: 1.046607, transition: 0.212674, maxSigma: 1.5)),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            StyledLayerToken(
                shape: .glassButtonRightHighlight,
                color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
                blend: .screen,
                opacity: 0.303929,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.600675),
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 615, y: 1300), focusSize: 54.2974, angle: 1.046607, transition: 0.212674, maxSigma: 1.5)),
                    .exposure(ev: 0.25)
                ],
                shadows: []
            )
        ]),
        GlassControlRecipe(name: .buttonSwitch, layers: [
            StyledLayerToken(
                shape: .glassButtonSwitchBase,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.600675),
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 585, y: 1462.5), focusSize: 54.2974, angle: 1.046607, transition: 0.212674, maxSigma: 1.5)),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            StyledLayerToken(
                shape: .glassButtonSwitchHighlight,
                color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
                blend: .screen,
                opacity: 0.303929,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.600675),
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 585, y: 1462.5), focusSize: 54.2974, angle: 1.046607, transition: 0.212674, maxSigma: 1.5)),
                    .exposure(ev: 0.25)
                ],
                shadows: []
            )
        ]),
        GlassControlRecipe(name: .gallery, layers: [
            StyledLayerToken(
                shape: .galleryBase,
                color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                blend: .overlay,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.600675),
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 135, y: 1462.5), focusSize: 54.2974, angle: 1.046607, transition: 0.212674, maxSigma: 1.5)),
                    .exposure(ev: 0.5)
                ],
                shadows: []
            ),
            StyledLayerToken(
                shape: .galleryTint,
                color: RGBA(red: 0.331792, green: 0.47657, blue: 0.490974, alpha: 1),
                blend: .screen,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.600675),
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 135, y: 1462.5), focusSize: 54.2974, angle: 1.046607, transition: 0.212674, maxSigma: 1.5)),
                    .exposure(ev: 0.25)
                ],
                shadows: []
            ),
            StyledLayerToken(
                shape: .galleryInnerHighlight,
                color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
                blend: .screen,
                opacity: 1,
                effects: [
                    .bloom(sigma: 3.5714, intensity: 0.600675),
                    .tiltShift(TiltShiftToken(kind: .linear, center: CGPoint(x: 135, y: 1462.5), focusSize: 54.2974, angle: 1.046607, transition: 0.212674, maxSigma: 1.5)),
                    .exposure(ev: 0.25)
                ],
                shadows: []
            )
        ])
    ]

    static let galleryThumbnail = GalleryThumbnailToken(
        mask: .galleryAvatarMask,
        maskDensity: 0.9101836993,
        frame: CGRect(x: 99, y: 1426.5, width: 72, height: 72)
    )

    static let icons: [StyledLayerToken] = [
        StyledLayerToken(
            shape: .iconFilters,
            color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 0.5, sigma: 1.7857)
            ]
        ),
        StyledLayerToken(
            shape: .iconGrid,
            color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 0.5, sigma: 1.7857)
            ]
        ),
        StyledLayerToken(
            shape: .iconAspectRatio,
            color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 0.5, sigma: 1.7857)
            ]
        ),
        StyledLayerToken(
            shape: .iconFlash,
            color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 0.5, sigma: 1.7857)
            ]
        ),
        StyledLayerToken(
            shape: .iconLivePhoto,
            color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 0.5, sigma: 1.7857)
            ]
        ),
        StyledLayerToken(
            shape: .iconCameraModes,
            color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.7857)
            ]
        ),
        StyledLayerToken(
            shape: .iconSwitchCamera,
            color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.7857)
            ]
        ),
        StyledLayerToken(
            shape: .iconSettings,
            color: RGBA(red: 0.960784, green: 0.941176, blue: 0.941176, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5, sigma: 1.7857)
            ]
        )
    ]

    static let lensLabels: [StyledLayerToken] = [
        StyledLayerToken(
            shape: .lensTickLeft,
            color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 0.698047, green: 0.698047, blue: 0.698047, alpha: 1), opacity: 1, sigma: 2.5)
            ]
        ),
        StyledLayerToken(
            shape: .lensTickCenter,
            color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 0.698047, green: 0.698047, blue: 0.698047, alpha: 1), opacity: 1, sigma: 2.5)
            ]
        ),
        StyledLayerToken(
            shape: .lensTickRight,
            color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 0.698047, green: 0.698047, blue: 0.698047, alpha: 1), opacity: 1, sigma: 2.5)
            ]
        ),
        StyledLayerToken(
            shape: .lensLabelLeft,
            color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 0.698047, green: 0.698047, blue: 0.698047, alpha: 1), opacity: 1, sigma: 2.5)
            ]
        ),
        StyledLayerToken(
            shape: .lensLabelCenter,
            color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 0.698047, green: 0.698047, blue: 0.698047, alpha: 1), opacity: 1, sigma: 2.5)
            ]
        ),
        StyledLayerToken(
            shape: .lensLabelRight,
            color: RGBA(red: 1, green: 1, blue: 1, alpha: 1),
            blend: .normal,
            opacity: 1,
            effects: [],
            shadows: [
                ShadowToken(color: RGBA(red: 0.698047, green: 0.698047, blue: 0.698047, alpha: 1), opacity: 1, sigma: 2.5)
            ]
        )
    ]

    static let lensDialTrack = LensDialTrackToken(
        pivot: CGPoint(x: 360, y: 1521.7739),
        edgeAngleStart: -60,
        edgeAngleStep: 0.5,
        edgeRadius: [
            484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873,
            484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873,
            484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873,
            484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873, 484.2873,
            484.2873, 484.2873, 484.2873, 484.2873, 485.8494, 487.389, 488.9061, 490.4008,
            491.8731, 493.3232, 494.7511, 496.157, 497.5409, 498.903, 500.2434, 501.5621,
            502.8593, 504.1351, 505.3894, 506.6225, 507.8347, 509.0259, 510.1963, 511.346,
            512.4752, 513.5839, 514.6724, 515.7406, 516.7888, 517.8171, 518.8254, 519.8141,
            520.7831, 521.7326, 522.6628, 523.5736, 524.4652, 525.3377, 526.1912, 527.0258,
            527.8416, 528.6386, 529.4171, 530.1769, 530.9184, 531.6414, 532.3461, 533.0327,
            533.7011, 534.3514, 534.9837, 535.5982, 536.1948, 536.7736, 537.3348, 537.8783,
            538.4043, 538.9128, 539.4039, 539.8776, 540.3342, 540.7735, 541.1953, 541.6,
            541.9877, 542.3585, 542.7125, 543.0498, 543.3704, 543.6744, 543.962, 544.2333,
            544.4878, 544.7257, 544.9475, 545.1533, 545.3433, 545.5176, 545.6762, 545.8186,
            545.9452, 546.0566, 546.1529, 546.2343, 546.3004, 546.351, 546.3871, 546.409,
            546.4168, 546.409, 546.3871, 546.351, 546.3004, 546.2344, 546.153, 546.0567,
            545.9453, 545.8187, 545.6764, 545.5178, 545.3436, 545.1536, 544.9478, 544.7261,
            544.4882, 544.2337, 543.9625, 543.6749, 543.3709, 543.0504, 542.7132, 542.3593,
            541.9885, 541.6008, 541.1962, 540.7744, 540.3351, 539.8786, 539.4049, 538.9139,
            538.4054, 537.8795, 537.336, 536.7749, 536.1961, 535.5995, 534.9851, 534.3528,
            533.7025, 533.0342, 532.3477, 531.643, 530.9199, 530.1786, 529.4187, 528.6403,
            527.8432, 527.0275, 526.1929, 525.3394, 524.4669, 523.5753, 522.6645, 521.7344,
            520.7848, 519.8158, 518.8271, 517.8187, 516.7905, 515.7423, 514.674, 513.5855,
            512.4767, 511.3475, 510.1977, 509.0272, 507.836, 506.6238, 505.3906, 504.1363,
            502.8604, 501.5631, 500.2443, 498.9039, 497.5418, 496.1578, 494.7518, 493.3238,
            491.8737, 490.4012, 488.9065, 487.3893, 485.8496, 484.2874, 484.2874, 484.2874,
            484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874,
            484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874,
            484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874,
            484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874, 484.2874,
            484.2874
        ],
        detentDegrees: 30,
        elementRange: 4,
        tick: LensDialTrackToken.ElementKind(
            restAngleLeft: 30.090365,
            restAngleCenter: 0,
            restAngleRight: -29.90947,
            restCenter: CGPoint(x: 360, y: 997.6786),
            baseInset: 22.321471,
            insetGrowthLeft: 15.957097,
            insetGrowthRight: 21.227756
        ),
        label: LensDialTrackToken.ElementKind(
            restAngleLeft: 30.113352,
            restAngleCenter: 0.013475,
            restAngleRight: -29.886422,
            restCenter: CGPoint(x: 359.8866, y: 1039.8055),
            baseInset: 64.448169,
            insetGrowthLeft: 15.743412,
            insetGrowthRight: 21.448206
        )
    )
}
