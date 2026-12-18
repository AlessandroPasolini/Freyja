// GENERADO por Tools/design-import/generate.py desde Design/Cámara copia.pxd y Design/CámaraMenú.pxd. No editar: regenerar.
// Valores calculados por el renderer de referencia en Python (Tools/design-import/calibration/reference.py).
import CoreGraphics

struct ReferenceSample {
    let point: CGPoint
    let spotlightGain: Double
    let leakTint: SIMD3<Double>
    let scrimBottomAlpha: Double
    let scrimTopAlpha: Double
    let pillRadialTiltShift: Double
    let buttonLinearTiltShift: Double
    let settingsPanelOffset: Double
    let settingsPanelGain: Double
}

struct ReferenceDialSample {
    let rotationDegrees: Double
    let index: Int
    let tickCenter: CGPoint
    let labelCenter: CGPoint
}

enum ReferenceValues {
    static let samples: [ReferenceSample] = [
            ReferenceSample(point: CGPoint(x: 360, y: 1000), spotlightGain: 1.18184911, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.746473, scrimTopAlpha: 0.783559, pillRadialTiltShift: 1, buttonLinearTiltShift: 1, settingsPanelOffset: 0.10416883, settingsPanelGain: 0.053924919),
            ReferenceSample(point: CGPoint(x: 100, y: 1150), spotlightGain: 0.942111827, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.746473, scrimTopAlpha: 0.783559, pillRadialTiltShift: 1, buttonLinearTiltShift: 1, settingsPanelOffset: 0.076974631, settingsPanelGain: 0.05305129),
            ReferenceSample(point: CGPoint(x: 600, y: 1100), spotlightGain: 0.988973223, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.746473, scrimTopAlpha: 0.783559, pillRadialTiltShift: 1, buttonLinearTiltShift: 1, settingsPanelOffset: 0.09366766, settingsPanelGain: 0.051760786),
            ReferenceSample(point: CGPoint(x: 360, y: 1360), spotlightGain: 1.708185024, leakTint: SIMD3<Double>(0.875173172, 0.772374071, 0.731237689), scrimBottomAlpha: 0.384977666, scrimTopAlpha: 0.783559, pillRadialTiltShift: 0, buttonLinearTiltShift: 1, settingsPanelOffset: 0.065680469, settingsPanelGain: 0.058543339),
            ReferenceSample(point: CGPoint(x: 402, y: 1342), spotlightGain: 1.689795609, leakTint: SIMD3<Double>(0.906076608, 0.808886958, 0.765478275), scrimBottomAlpha: 0.427113411, scrimTopAlpha: 0.783559, pillRadialTiltShift: 0.025404575, buttonLinearTiltShift: 1, settingsPanelOffset: 0.06565225, settingsPanelGain: 0.060070783),
            ReferenceSample(point: CGPoint(x: 300, y: 1462.5), spotlightGain: 0.634485994, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.154846493, scrimTopAlpha: 0.783559, pillRadialTiltShift: 0, buttonLinearTiltShift: 1, settingsPanelOffset: 0.067015145, settingsPanelGain: 0.047473417),
            ReferenceSample(point: CGPoint(x: 360, y: 1300), spotlightGain: 1.778781918, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.522752277, scrimTopAlpha: 0.783559, pillRadialTiltShift: 0.344094571, buttonLinearTiltShift: 1, settingsPanelOffset: 0.064689957, settingsPanelGain: 0.066003256),
            ReferenceSample(point: CGPoint(x: 330, y: 1250), spotlightGain: 1.692817775, leakTint: SIMD3<Double>(1.095174172, 1.086861478, 1.08728385), scrimBottomAlpha: 0.625938179, scrimTopAlpha: 0.783559, pillRadialTiltShift: 0.932722059, buttonLinearTiltShift: 1, settingsPanelOffset: 0.063449917, settingsPanelGain: 0.070437718),
            ReferenceSample(point: CGPoint(x: 180, y: 1480), spotlightGain: 0.180033901, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.120534821, scrimTopAlpha: 0.783559, pillRadialTiltShift: 0.577654956, buttonLinearTiltShift: 1, settingsPanelOffset: 0.066705704, settingsPanelGain: 0.049939996),
            ReferenceSample(point: CGPoint(x: 520, y: 1462.5), spotlightGain: 0.333966395, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.154846493, scrimTopAlpha: 0.783559, pillRadialTiltShift: 0.313657761, buttonLinearTiltShift: 1, settingsPanelOffset: 0.066316967, settingsPanelGain: 0.047751276),
            ReferenceSample(point: CGPoint(x: 40, y: 700), spotlightGain: 0.668818189, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.746473, scrimTopAlpha: 0.783559, pillRadialTiltShift: 1, buttonLinearTiltShift: 1, settingsPanelOffset: 0.140460182, settingsPanelGain: 0.03904612),
            ReferenceSample(point: CGPoint(x: 200, y: 900), spotlightGain: 0.946321254, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.746473, scrimTopAlpha: 0.783559, pillRadialTiltShift: 1, buttonLinearTiltShift: 1, settingsPanelOffset: 0.120832912, settingsPanelGain: 0.043477709),
            ReferenceSample(point: CGPoint(x: 650, y: 1500), spotlightGain: 0.034598085, leakTint: SIMD3<Double>(1, 1, 1), scrimBottomAlpha: 0.084299464, scrimTopAlpha: 0.783559, pillRadialTiltShift: 1, buttonLinearTiltShift: 1, settingsPanelOffset: 0.064905027, settingsPanelGain: 0.047302589)
        ]

    static let dialSamples: [ReferenceDialSample] = [
            ReferenceDialSample(rotationDegrees: 0, index: -2, tickCenter: CGPoint(x: 746.2863, y: 1298.7514), labelCenter: CGPoint(x: 709.6603, y: 1319.8974)),
            ReferenceDialSample(rotationDegrees: 0, index: -1, tickCenter: CGPoint(x: 604.0178, y: 1097.5761), labelCenter: CGPoint(x: 582.8562, y: 1134.0024)),
            ReferenceDialSample(rotationDegrees: 0, index: 0, tickCenter: CGPoint(x: 360, y: 997.6786), labelCenter: CGPoint(x: 359.8866, y: 1039.8055)),
            ReferenceDialSample(rotationDegrees: 0, index: 1, tickCenter: CGPoint(x: 114.1964, y: 1097.5761), labelCenter: CGPoint(x: 135.1617, y: 1134.1157)),
            ReferenceDialSample(rotationDegrees: 0, index: 2, tickCenter: CGPoint(x: -29.7098, y: 1296.7748), labelCenter: CGPoint(x: 6.6342, y: 1317.7581)),
            ReferenceDialSample(rotationDegrees: 12.5, index: -2, tickCenter: CGPoint(x: 692.0895, y: 1217.4699), labelCenter: CGPoint(x: 660.9421, y: 1246.0112)),
            ReferenceDialSample(rotationDegrees: 12.5, index: -1, tickCenter: CGPoint(x: 513.3851, y: 1032.6047), labelCenter: CGPoint(x: 500.6036, y: 1072.7344)),
            ReferenceDialSample(rotationDegrees: 12.5, index: 0, tickCenter: CGPoint(x: 247.7692, y: 1015.5334), labelCenter: CGPoint(x: 256.7782, y: 1056.6882)),
            ReferenceDialSample(rotationDegrees: 12.5, index: 1, tickCenter: CGPoint(x: 52.3094, y: 1187.05), labelCenter: CGPoint(x: 80.6349, y: 1218.1087)),
            ReferenceDialSample(rotationDegrees: 12.5, index: 2, tickCenter: CGPoint(x: -66.7423, y: 1387.2226), labelCenter: CGPoint(x: -26.7507, y: 1399.8319)),
            ReferenceDialSample(rotationDegrees: -30, index: -2, tickCenter: CGPoint(x: 800.7381, y: 1521.7739), labelCenter: CGPoint(x: 758.3909, y: 1521.7739)),
            ReferenceDialSample(rotationDegrees: -30, index: -1, tickCenter: CGPoint(x: 745.9586, y: 1298.1267), labelCenter: CGPoint(x: 709.2914, y: 1319.1862)),
            ReferenceDialSample(rotationDegrees: -30, index: 0, tickCenter: CGPoint(x: 604.5802, y: 1098.1486), labelCenter: CGPoint(x: 583.4143, y: 1134.5988)),
            ReferenceDialSample(rotationDegrees: -30, index: 1, tickCenter: CGPoint(x: 359.1734, y: 997.6807), labelCenter: CGPoint(x: 359.0465, y: 1039.808)),
            ReferenceDialSample(rotationDegrees: -30, index: 2, tickCenter: CGPoint(x: 114.7601, y: 1097.006), labelCenter: CGPoint(x: 135.7968, y: 1133.4425)),
            ReferenceDialSample(rotationDegrees: 47, index: -2, tickCenter: CGPoint(x: 476.4796, y: 1017.2454), labelCenter: CGPoint(x: 467.0006, y: 1058.3033)),
            ReferenceDialSample(rotationDegrees: 47, index: -1, tickCenter: CGPoint(x: 209.0812, y: 1030.916), labelCenter: CGPoint(x: 221.2835, y: 1071.2487)),
            ReferenceDialSample(rotationDegrees: 47, index: 0, tickCenter: CGPoint(x: 28.3817, y: 1212.5348), labelCenter: CGPoint(x: 59.0443, y: 1241.2605)),
            ReferenceDialSample(rotationDegrees: 47, index: 1, tickCenter: CGPoint(x: -75.5117, y: 1421.9513), labelCenter: CGPoint(x: -34.6813, y: 1431.4766)),
            ReferenceDialSample(rotationDegrees: 47, index: 2, tickCenter: CGPoint(x: -67.8248, y: 1652.5731), labelCenter: CGPoint(x: -27.7257, y: 1640.3135))
        ]
}
