import Foundation

/// Estado de un parámetro con escala: modo, valor elegido y bloqueo.
nonisolated struct ParameterSetting: Equatable, Sendable {
    var mode: ParameterMode
    /// Índice en la escala del parámetro; se conserva en los modos automáticos para volver al mismo valor.
    var index: Int
    var isLocked = false
}

/// Lo que hace un botón central del panel. No siempre es un valor: puede elegir un modo, una referencia o un estado.
nonisolated enum ParameterChipAction: Equatable, Sendable {
    /// Auto, AF-S, AF-C, MF. Volver a pulsar Auto regresa al valor manual de la escala.
    case mode(ParameterMode)
    /// Una referencia de la escala (Luz de día, ISO 400, f/2,8): pasa a manual con ese valor.
    case reference(Int)
    /// Tinte: −1 = verde, 0 = neutro, 1 = magenta. Está elegido mientras el valor tenga ese signo.
    case tintSide(Int)
    case shutterMode(ShutterMode)
    /// Solo en vídeo: la escala de obturación en tiempo o en ángulo.
    case shutterScale(ShutterScale)
}

nonisolated struct ParameterChip: Equatable, Sendable {
    let action: ParameterChipAction
    /// Ya traducido; el panel lo escribe en mayúsculas.
    let text: String
    let accessibilityLabel: String
    let isSelected: Bool
}

/// Lo que dibuja un panel de parámetro, ya resuelto para el estado actual.
nonisolated struct ParameterPanelContent: Equatable, Sendable {
    let option: SettingsSheetOption
    let title: String
    /// El valor grande: el de la escala, o el modo si no es manual («AUTO», «AF-C», «BULB»).
    let valueText: String
    let spokenValue: String
    let scaleAccessibilityLabel: String
    let scaleCount: Int
    let selectedIndex: Int
    /// Valor de partida, marcado con un punto sobre su marca.
    let defaultIndex: Int
    /// La marca central va en amarillo cuando el valor de la escala es el que manda (modo manual).
    let isScaleInEffect: Bool
    let minimumText: String
    let maximumText: String
    let chips: [ParameterChip]
    let isLocked: Bool
    let isAtDefault: Bool
    /// Botones redondos de abajo (diseño v2, Config): funciones propias del parámetro, como mucho dos, en el orden de
    /// los huecos (izquierdo, derecho). Sin acción, el hueco no se dibuja.
    var contextActions: [ParameterContextAction] = []
}

/// Función contextual de un parámetro en uno de los dos botones redondos de abajo del panel. Todavía no hay ninguna:
/// el autor elegirá cuáles (ver FREYJA_SPEC.md §2.5).
nonisolated struct ParameterContextAction: Equatable, Sendable, Identifiable {
    let id: String
    let title: String
    let symbol: String
    var isOn = false

    /// Huecos de botón que hay en el panel.
    static let slotCount = 2
}

/// Los siete paneles de parámetro de la hoja de ajustes. Cada acción devuelve la respuesta háptica que toca, o `nil` si no
/// cambió nada. Por ahora la captura no lee estos valores.
nonisolated struct ParameterPanels: Equatable, Sendable {
    var shutter = ShutterSettings()
    private(set) var settings: [SettingsSheetOption: ParameterSetting] = Dictionary(uniqueKeysWithValues:
        ParameterPanels.scaledOptions.map { ($0, ParameterPanels.defaultSetting(for: $0)) })

    /// Parámetros con escala propia, aparte de obturación.
    static let scaledOptions: [SettingsSheetOption] = [.whiteBalance, .iso, .depth, .tint, .exposureCompensation, .aperture]

    static func defaultSetting(for option: SettingsSheetOption) -> ParameterSetting {
        let catalog = ParameterCatalog.self
        return switch option {
        case .whiteBalance: ParameterSetting(mode: .automatic, index: catalog.index(of: catalog.daylightKelvin, in: catalog.whiteBalanceKelvin))
        case .iso: ParameterSetting(mode: .automatic, index: catalog.index(of: 100, in: catalog.iso))
        case .depth: ParameterSetting(mode: .autofocusContinuous, index: catalog.index(of: catalog.defaultFocusDistance, in: catalog.focusDistances))
        case .tint: ParameterSetting(mode: .manual, index: catalog.index(of: 0, in: catalog.tint))
        case .exposureCompensation: ParameterSetting(mode: .manual, index: catalog.index(of: 0, in: catalog.exposureCompensation))
        case .aperture: ParameterSetting(mode: .automatic, index: catalog.index(of: 1.8, in: catalog.apertures))
        case .shutter, .macro, .level, .zebra: ParameterSetting(mode: .manual, index: 0)
        }
    }

    static func values(for option: SettingsSheetOption) -> [Double] {
        switch option {
        case .whiteBalance: ParameterCatalog.whiteBalanceKelvin
        case .iso: ParameterCatalog.iso
        case .depth: ParameterCatalog.focusDistances
        case .tint: ParameterCatalog.tint
        case .exposureCompensation: ParameterCatalog.exposureCompensation
        case .aperture: ParameterCatalog.apertures
        case .shutter, .macro, .level, .zebra: []
        }
    }

    static func text(_ value: Double, for option: SettingsSheetOption) -> String {
        switch option {
        case .whiteBalance: ParameterCatalog.kelvinText(value)
        case .iso: ParameterCatalog.isoText(value)
        case .depth: ParameterCatalog.focusText(value)
        case .tint: ParameterCatalog.tintText(value)
        case .exposureCompensation: ParameterCatalog.exposureCompensationText(value)
        case .aperture: ParameterCatalog.apertureText(value)
        case .shutter, .macro, .level, .zebra: ""
        }
    }

    func setting(_ option: SettingsSheetOption) -> ParameterSetting {
        settings[option] ?? Self.defaultSetting(for: option)
    }

    func isLocked(_ option: SettingsSheetOption) -> Bool {
        option == .shutter ? shutter.isLocked : setting(option).isLocked
    }

    // MARK: - Obturación

    func showsShutterAngle(captureMode: CaptureMode) -> Bool { captureMode == .video && shutter.videoScale == .angle }

    private func shutterValues(captureMode: CaptureMode) -> [Double] {
        showsShutterAngle(captureMode: captureMode) ? ShutterAngles.all : ShutterSpeeds.all
    }

    private func shutterIndex(captureMode: CaptureMode) -> Int {
        showsShutterAngle(captureMode: captureMode) ? shutter.angleIndex : shutter.speedIndex
    }

    private func shutterText(_ index: Int, captureMode: CaptureMode) -> String {
        showsShutterAngle(captureMode: captureMode) ? ShutterAngles.text(ShutterAngles.all[index]) : ShutterSpeeds.text(ShutterSpeeds.all[index])
    }

    private func shutterSpokenText(_ index: Int, captureMode: CaptureMode) -> String {
        showsShutterAngle(captureMode: captureMode) ? ShutterAngles.spokenText(ShutterAngles.all[index])
            : ShutterSpeeds.spokenText(ShutterSpeeds.all[index])
    }

    /// Bulb es una exposición larga de foto: en vídeo no existe y se vuelve a Auto.
    mutating func captureModeChanged(to mode: CaptureMode) {
        if mode == .video, shutter.mode == .bulb { shutter.mode = .automatic }
    }

    // MARK: - Contenido

    func content(for option: SettingsSheetOption, captureMode: CaptureMode) -> ParameterPanelContent {
        option == .shutter ? shutterContent(captureMode: captureMode) : scaledContent(for: option)
    }

    private func shutterContent(captureMode: CaptureMode) -> ParameterPanelContent {
        let values = shutterValues(captureMode: captureMode)
        let index = shutterIndex(captureMode: captureMode)
        let showsAngle = showsShutterAngle(captureMode: captureMode)
        let scaleText = shutterText(index, captureMode: captureMode)
        let valueText = switch shutter.mode {
        case .automatic: String(localized: "Auto")
        case .bulb: String(localized: "Bulb")
        case .manual: scaleText
        }
        let spoken = switch shutter.mode {
        case .automatic: String(localized: "Automático, \(shutterSpokenText(index, captureMode: captureMode))")
        case .bulb: String(localized: "Bulb")
        case .manual: shutterSpokenText(index, captureMode: captureMode)
        }
        var chips = [ParameterChip(action: .shutterMode(.automatic), text: String(localized: "Auto"),
                                   accessibilityLabel: String(localized: "Modo automático"), isSelected: shutter.mode == .automatic)]
        if captureMode == .photo {
            chips.append(ParameterChip(action: .shutterMode(.bulb), text: String(localized: "Bulb"),
                                       accessibilityLabel: String(localized: "Modo Bulb"), isSelected: shutter.mode == .bulb))
        } else {
            for scale in ShutterScale.allCases {
                let text = scale == .speed ? String(localized: "Velocidad") : String(localized: "Ángulo")
                chips.append(ParameterChip(action: .shutterScale(scale), text: text, accessibilityLabel: text,
                                           isSelected: shutter.mode == .manual && shutter.videoScale == scale))
            }
        }
        let defaults = ShutterSettings()
        let isAtDefault = shutter.mode == defaults.mode && shutter.speedIndex == defaults.speedIndex
            && shutter.angleIndex == defaults.angleIndex && shutter.videoScale == defaults.videoScale
        return ParameterPanelContent(
            option: .shutter, title: SettingsSheetOption.shutter.title, valueText: valueText, spokenValue: spoken,
            scaleAccessibilityLabel: showsAngle ? String(localized: "Ángulo de obturación") : String(localized: "Velocidad de obturación"),
            scaleCount: values.count, selectedIndex: index,
            defaultIndex: showsAngle ? ShutterAngles.defaultIndex : ShutterSpeeds.defaultIndex,
            isScaleInEffect: shutter.mode == .manual,
            minimumText: shutterText(0, captureMode: captureMode), maximumText: shutterText(values.count - 1, captureMode: captureMode),
            chips: chips, isLocked: shutter.isLocked, isAtDefault: isAtDefault)
    }

    private func scaledContent(for option: SettingsSheetOption) -> ParameterPanelContent {
        let current = setting(option)
        let defaults = Self.defaultSetting(for: option)
        let values = Self.values(for: option)
        let scaleText = Self.text(values[current.index], for: option)
        let valueText = switch current.mode {
        case .automatic: String(localized: "Auto")
        case .autofocusSingle: "AF-S"
        case .autofocusContinuous: "AF-C"
        case .manual, .bulb: scaleText
        }
        let spoken = current.mode == .manual ? scaleText : "\(valueText), \(scaleText)"
        var minimumText = Self.text(values[0], for: option)
        var maximumText = Self.text(values[values.count - 1], for: option)
        if option == .tint {
            minimumText = String(localized: "V \(minimumText)")
            maximumText = String(localized: "M \(maximumText)")
        }
        return ParameterPanelContent(
            option: option, title: option.title, valueText: valueText, spokenValue: spoken,
            scaleAccessibilityLabel: option.title, scaleCount: values.count, selectedIndex: current.index,
            defaultIndex: defaults.index, isScaleInEffect: current.mode == .manual,
            minimumText: minimumText, maximumText: maximumText, chips: chips(for: option, current: current, values: values),
            isLocked: current.isLocked, isAtDefault: current.mode == defaults.mode && current.index == defaults.index)
    }

    private func chips(for option: SettingsSheetOption, current: ParameterSetting, values: [Double]) -> [ParameterChip] {
        let automatic = ParameterChip(action: .mode(.automatic), text: String(localized: "Auto"),
                                      accessibilityLabel: String(localized: "Modo automático"), isSelected: current.mode == .automatic)
        func reference(_ value: Double, text: String, accessibilityLabel: String? = nil) -> ParameterChip {
            let index = ParameterCatalog.index(of: value, in: values)
            return ParameterChip(action: .reference(index), text: text, accessibilityLabel: accessibilityLabel ?? text,
                                 isSelected: current.mode == .manual && current.index == index)
        }
        func mode(_ mode: ParameterMode, text: String, accessibilityLabel: String) -> ParameterChip {
            ParameterChip(action: .mode(mode), text: text, accessibilityLabel: accessibilityLabel, isSelected: current.mode == mode)
        }
        switch option {
        case .whiteBalance:
            return [automatic,
                    reference(ParameterCatalog.daylightKelvin, text: String(localized: "Luz de día")),
                    reference(ParameterCatalog.cloudyKelvin, text: String(localized: "Nublado")),
                    reference(ParameterCatalog.tungstenKelvin, text: String(localized: "Tungsteno"))]
        case .iso:
            return [automatic] + ParameterCatalog.isoReferences.map {
                reference($0, text: ParameterCatalog.isoText($0), accessibilityLabel: "ISO \(ParameterCatalog.isoText($0))")
            }
        case .depth:
            return [mode(.autofocusSingle, text: "AF-S", accessibilityLabel: String(localized: "Enfoque automático único")),
                    mode(.autofocusContinuous, text: "AF-C", accessibilityLabel: String(localized: "Enfoque automático continuo")),
                    mode(.manual, text: "MF", accessibilityLabel: String(localized: "Enfoque manual"))]
        case .tint:
            let side = Self.tintSide(values[current.index])
            return [ParameterChip(action: .tintSide(0), text: String(localized: "Neutro"), accessibilityLabel: String(localized: "Neutro"),
                                  isSelected: side == 0),
                    ParameterChip(action: .tintSide(-1), text: String(localized: "Verde"), accessibilityLabel: String(localized: "Verde"),
                                  isSelected: side < 0),
                    ParameterChip(action: .tintSide(1), text: String(localized: "Magenta"), accessibilityLabel: String(localized: "Magenta"),
                                  isSelected: side > 0)]
        case .exposureCompensation:
            return ParameterCatalog.exposureCompensationReferences.map {
                reference($0, text: ParameterCatalog.exposureCompensationShortText($0))
            }
        case .aperture:
            return [automatic] + ParameterCatalog.apertureReferences.map { reference($0, text: ParameterCatalog.apertureText($0)) }
        case .shutter, .macro, .level, .zebra:
            return []
        }
    }

    private static func tintSide(_ tint: Double) -> Int { abs(tint) < 0.001 ? 0 : (tint < 0 ? -1 : 1) }

    // MARK: - Acciones

    /// Mover la escala elige ese valor y pasa a manual (MF en profundidad).
    mutating func setIndex(_ index: Int, for option: SettingsSheetOption, captureMode: CaptureMode) -> HapticToken? {
        if option == .shutter {
            guard !shutter.isLocked else { return nil }
            let count = shutterValues(captureMode: captureMode).count
            let clamped = min(max(index, 0), count - 1)
            guard clamped != shutterIndex(captureMode: captureMode) || shutter.mode != .manual else { return nil }
            if showsShutterAngle(captureMode: captureMode) { shutter.angleIndex = clamped } else { shutter.speedIndex = clamped }
            shutter.mode = .manual
            return CameraMotionTokens.parameterScaleTickHaptic
        }
        var current = setting(option)
        guard !current.isLocked, !Self.values(for: option).isEmpty else { return nil }
        let clamped = min(max(index, 0), Self.values(for: option).count - 1)
        guard clamped != current.index || current.mode != .manual else { return nil }
        current.index = clamped
        current.mode = .manual
        settings[option] = current
        return CameraMotionTokens.parameterScaleTickHaptic
    }

    /// Los botones − y + mueven la escala una marca.
    mutating func step(by delta: Int, for option: SettingsSheetOption, captureMode: CaptureMode) -> HapticToken? {
        let current = option == .shutter ? shutterIndex(captureMode: captureMode) : setting(option).index
        return setIndex(current + delta, for: option, captureMode: captureMode)
    }

    mutating func select(_ action: ParameterChipAction, for option: SettingsSheetOption, captureMode: CaptureMode) -> HapticToken? {
        guard !isLocked(option) else { return nil }
        switch action {
        case .shutterMode(let mode):
            guard mode != .manual, mode != .bulb || captureMode == .photo else { return nil }
            shutter.mode = shutter.mode == mode ? .manual : mode
        case .shutterScale(let scale):
            guard captureMode == .video, shutter.videoScale != scale || shutter.mode != .manual else { return nil }
            shutter.videoScale = scale
            shutter.mode = .manual
        case .mode(let mode):
            var current = setting(option)
            if mode == .automatic, current.mode == .automatic {
                current.mode = .manual
            } else {
                guard current.mode != mode else { return nil }
                current.mode = mode
            }
            settings[option] = current
        case .reference(let index):
            var current = setting(option)
            guard current.mode != .manual || current.index != index else { return nil }
            current.mode = .manual
            current.index = index
            settings[option] = current
        case .tintSide(let side):
            var current = setting(option)
            let values = Self.values(for: option)
            guard Self.tintSide(values[current.index]) != side else { return nil }
            current.mode = .manual
            current.index = ParameterCatalog.index(of: Double(side) * ParameterCatalog.tintReference, in: values)
            settings[option] = current
        }
        return CameraMotionTokens.parameterModeHaptic
    }

    /// Vuelve al valor y al modo de partida; bloqueado, no hace nada.
    mutating func reset(_ option: SettingsSheetOption, captureMode: CaptureMode) -> HapticToken? {
        guard !isLocked(option), !content(for: option, captureMode: captureMode).isAtDefault else { return nil }
        if option == .shutter {
            shutter = ShutterSettings()
        } else {
            settings[option] = Self.defaultSetting(for: option)
        }
        return CameraMotionTokens.parameterModeHaptic
    }

    mutating func toggleLock(_ option: SettingsSheetOption) -> HapticToken {
        let isLocked: Bool
        if option == .shutter {
            shutter.isLocked.toggle()
            isLocked = shutter.isLocked
        } else {
            var current = setting(option)
            current.isLocked.toggle()
            settings[option] = current
            isLocked = current.isLocked
        }
        return isLocked ? CameraMotionTokens.parameterLockHaptic : CameraMotionTokens.parameterUnlockHaptic
    }
}
