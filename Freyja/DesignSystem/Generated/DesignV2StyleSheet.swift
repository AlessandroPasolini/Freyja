// GENERADO por Tools/design-import/generate.py desde Design/v2/*.pxd. No editar: regenerar.
// Diseño v2 en puntos de diseño del lienzo de la pantalla principal (720 × 1560), origen arriba a la izquierda.
// Las capas del v2 tienen nombres genéricos: el nombre de cada token lo pone freyja_design/v2.py.
import CoreGraphics

nonisolated enum DesignV2StyleSheet {
    /// Pantalla sin permiso de cámara (NoCamera.pxd).
    enum NoCamera {
        static let title: DesignV2Text = DesignV2Text(frame: CGRect(x: 121.2698, y: 603.4921, width: 477.1429, height: 255.2381), size: 45.7143, weight: .bold, gray: 1, opacity: 1)
        static let titleRuns: DesignV2TextRuns = DesignV2TextRuns(sizes: [45.7143, 22.8571, 20.3175], grays: [1, 0.7294, 0.7294])
        static let bloom: DesignV2Bloom = DesignV2Bloom(radius: 9.5238, intensity: 0.7482)
        static let buttonLabel: DesignV2Text = DesignV2Text(frame: CGRect(x: 270.7937, y: 896.5079, width: 178.4127, height: 36.1905), size: 30.4762, weight: .regular, gray: 0, opacity: 1)
        static let button: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 160, y: 871.4286, width: 399.6825, height: 86.6667), cornerRadius: 43.3333, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
    }

    /// Panel de parámetro genérico (Configs.pxd).
    enum Config {
        static let title: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 319.3651, y: 1240.3142, width: 80.6349, height: 26.0383), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let backButton: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 40, y: 1213.3333, width: 80, height: 80), cornerRadius: 40, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let backButtonTint: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 40, y: 1213.3333, width: 80, height: 80), cornerRadius: 40, isContinuous: false, color: RGBA(red: 0.9608, green: 0.9412, blue: 0.9412, alpha: 1), opacity: 0.3039)
        static let backGlyph: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 72.381, y: 1240.0269, width: 15.2381, height: 26.613), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let pinButton: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 599.6825, y: 1213.3333, width: 80, height: 80), cornerRadius: 40, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let leadingButton: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 40, y: 1437.1429, width: 80, height: 80), cornerRadius: 40, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let trailingButton: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 599.6825, y: 1437.1429, width: 80, height: 80), cornerRadius: 40, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let wheelTicks: DesignV2Ticks = DesignV2Ticks(centersX: [132.6984, 150.1587, 167.619, 185.0794, 202.5397, 220, 237.4603, 254.9206, 272.381, 289.8413, 307.3016, 324.762, 342.2222, 377.7779, 395.2381, 412.6984, 430.1587, 447.6191, 465.0795, 482.5397, 500, 517.4603, 534.9207, 552.381, 569.8414, 587.3016], top: 1318.0952, height: 50.7937, strokeColor: RGBA(red: 0.4392, green: 0.4392, blue: 0.4392, alpha: 1), strokeWidth: 1.9048)
        static let wheelCenter: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 360, y: 1313.0159, width: 0, height: 60.9524), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let segmentedTrack: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 200, y: 1447.9365, width: 320, height: 50.7937), cornerRadius: 25.3968, isContinuous: false, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.604)
        static let segmentedSelection: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 205.0794, y: 1453.0159, width: 162.5397, height: 40.6349), cornerRadius: 20.3175, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let segmentedFirstLabel: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 259.4746, y: 1465.6618, width: 53.3835, height: 15.7824), color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 1)
        static let segmentedSecondLabel: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 405.0782, y: 1465.2723, width: 69.4344, height: 16.3281), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
    }

    /// Hoja de ajustes con el segmentado de perfiles (Menu.pxd).
    enum Menu {
        static let segmentedTrack: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 120, y: 611.4286, width: 480, height: 50.7937), cornerRadius: 25.3968, isContinuous: false, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.604)
        static let segmentedSelection: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 125.0794, y: 616.5079, width: 162.5397, height: 40.6349), cornerRadius: 20.3175, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let segmentedFirstLabel: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 179.4746, y: 629.1538, width: 53.3835, height: 15.7824), color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 1)
        static let segmentedSecondLabel: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 325.0782, y: 628.7643, width: 69.4344, height: 16.3281), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let segmentedThirdLabel: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 488.3404, y: 629.5228, width: 50.3362, height: 15.0721), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let panel: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 40, y: 680.8326, width: 640, height: 839.2983), cornerRadius: 72.9825, isContinuous: false, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.7985)
        static let grabber: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 317.8947, y: 702.587, width: 84.2105, height: 8.421), cornerRadius: 4.2105, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 0.6028)
        static let optionCircles: [CGRect] = [
            CGRect(x: 96.4912, y: 777.6747, width: 122.1053, height: 122.1053),
            CGRect(x: 298.5965, y: 777.6747, width: 122.1053, height: 122.1053),
            CGRect(x: 500.7018, y: 777.6747, width: 122.1053, height: 122.1053),
            CGRect(x: 96.8421, y: 1009.2537, width: 122.1053, height: 122.1053),
            CGRect(x: 298.9474, y: 1009.2537, width: 122.1053, height: 122.1053),
            CGRect(x: 501.0526, y: 1009.2537, width: 122.1053, height: 122.1053),
            CGRect(x: 96.4912, y: 1240.8326, width: 122.1053, height: 122.1053),
            CGRect(x: 298.5965, y: 1240.8326, width: 122.1053, height: 122.1053),
            CGRect(x: 500.7018, y: 1240.8326, width: 122.1053, height: 122.1053),
        ]
    }

    /// Selector de filtros sobre la barra inferior (Filters.pxd).
    enum Filters {
        static let title: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 240, y: 1213.3333, width: 240, height: 26.6667), color: RGBA(red: 0.9608, green: 0.9412, blue: 0.9412, alpha: 1), opacity: 1)
        static let backButton: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 40, y: 1186.6667, width: 80, height: 80), cornerRadius: 40, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let backGlyph: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 72.381, y: 1213.3602, width: 15.2381, height: 26.613), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let previousThumbnail: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 129.7246, y: 1275.2381, width: 142.2222, height: 142.2222), cornerRadius: 29.8494, isContinuous: true, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let currentThumbnail: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 286.5337, y: 1275.2381, width: 142.2222, height: 142.2222), cornerRadius: 29.8494, isContinuous: true, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let nextThumbnail: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 443.3429, y: 1275.2381, width: 142.2222, height: 142.2222), cornerRadius: 29.8494, isContinuous: true, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let customizeButton: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 240, y: 1447.9365, width: 240, height: 50.7937), cornerRadius: 25.3968, isContinuous: false, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let customizeLabel: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 307.3115, y: 1466.3194, width: 106.7659, height: 14.494), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
    }

    /// Botón de grabar, detener, pausa y tiempo (Record-recording.pxd).
    enum Recording {
        static let pauseGlyph: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 91.746, y: 1285.7143, width: 26.6667, height: 28.5714), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let stopSymbol: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 335.873, y: 1275.873, width: 48.254, height: 48.254), cornerRadius: 8.5665, isContinuous: true, color: RGBA(red: 1, green: 0, blue: 0, alpha: 1), opacity: 1)
        static let stopRing: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 300.9524, y: 1240.9524, width: 117.4603, height: 117.4603), cornerRadius: 58.7302, isContinuous: false, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.9174)
        static let stopFace: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 301.2698, y: 1241.2698, width: 116.8254, height: 116.8254), cornerRadius: 58.4127, isContinuous: false, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 1)
        static let recordFace: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 301.2698, y: 1241.2698, width: 116.8254, height: 116.8254), cornerRadius: 58.4127, isContinuous: false, color: RGBA(red: 1, green: 0, blue: 0, alpha: 1), opacity: 1)
        static let timerLabel: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 324.7619, y: 1451.9246, width: 70.4762, height: 21.2547), color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 1)
        static let timerBackground: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 217.1429, y: 1425.0794, width: 285.7143, height: 74.9206), cornerRadius: 37.4603, isContinuous: false, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.5)
    }

    /// Paneles contextuales: Main 1 y 2 oscuros, Special 1 y 2 de cristal claro (Contextual.pxd).
    enum Contextual {
        static let main1: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 9.8413, y: 216.5079, width: 309.8413, height: 216.8254), cornerRadius: 10.9651, isContinuous: true, color: RGBA(red: 0.1939, green: 0.1939, blue: 0.1939, alpha: 1), opacity: 0.7511)
        static let main2: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 400.6349, y: 946.6667, width: 309.8413, height: 216.8254), cornerRadius: 10.9651, isContinuous: true, color: RGBA(red: 0.1939, green: 0.1939, blue: 0.1939, alpha: 1), opacity: 0.7511)
        static let special1: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 360, y: 216.5079, width: 350.4762, height: 216.8254), cornerRadius: 10.9651, isContinuous: true, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 0.7511)
        static let special2: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 0, y: 946.6667, width: 350.4762, height: 216.8254), cornerRadius: 10.9651, isContinuous: true, color: RGBA(red: 1, green: 1, blue: 1, alpha: 1), opacity: 0.7511)
        static let mainContent: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 24.4444, y: 229.2063, width: 280.6349, height: 191.4286), cornerRadius: 10.9651, isContinuous: true, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 1)
        static let specialContent: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 376.5183, y: 229.2063, width: 317.4395, height: 191.4286), cornerRadius: 10.9651, isContinuous: true, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 1)
        static let title: DesignV2Text = DesignV2Text(frame: CGRect(x: 81.2698, y: 217.7778, width: 157.1429, height: 40.9524), size: 20.3175, weight: .regular, gray: 1, opacity: 1)
    }

    /// Rueda del zoom (MainZoom.pxd).
    enum Zoom {
        static let wheel: DesignV2Shape = DesignV2Shape(frame: CGRect(x: 26.4286, y: 930, width: 667.1429, height: 667.1429), cornerRadius: 333.5714, isContinuous: false, color: RGBA(red: 0, green: 0, blue: 0, alpha: 1), opacity: 0.3512)
        static let currentFactorLabel: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 350.7143, y: 1011.7857, width: 17.5028, height: 28.8296), color: RGBA(red: 0.9255, green: 0.7451, blue: 0.1569, alpha: 1), opacity: 1)
        static let currentFocalLabel: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 350.7143, y: 1047.5, width: 11.9113, height: 41.5235), color: RGBA(red: 0.9255, green: 0.7451, blue: 0.1569, alpha: 1), opacity: 0.4)
        static let centerTick: DesignV2Glyph = DesignV2Glyph(frame: CGRect(x: 360, y: 940.7143, width: 0, height: 32.1429), color: RGBA(red: 0.9255, green: 0.7451, blue: 0.1569, alpha: 1), opacity: 1)
    }
}
