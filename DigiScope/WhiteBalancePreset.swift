//
// File: DigiScope/WhiteBalancePreset.swift
// Description: White-balance presets beside the Temp (kelvin) slider (plan J7, research R7; Design/White-Balance-Presets.md):
//              Auto, Daylight, Cloudy, Shade, Tungsten, Fluorescent. A preset is not stored on its own: Auto is the auto
//              white balance, the others are Manual at the preset's kelvin with tint 0, so the preset shown is read back
//              from the saved white balance (mode, temperature, tint). That way each mode's own settings, saved
//              configurations, the remotes and settings saved before presets existed all carry it with no format change;
//              moving the Temp or Tint slider off the value makes it "Custom". Kelvin values are Adobe Camera Raw /
//              Lightroom's presets (Tungsten 2850 K = CIE illuminant A; Fluorescent 3800 K). Same table as Android
//              (WhiteBalance.kt, WbPreset). Pure (Foundation only), checked by Tools/WhiteBalance/WhiteBalancePresetCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J7)
// Created: 2026-12-30
//

import Foundation

enum WhiteBalancePreset: String, CaseIterable, Codable {
    case auto, daylight, cloudy, shade, tungsten, fluorescent

    /// The preset's colour temperature; nil for Auto (the camera measures it).
    var kelvin: Float? {
        switch self {
        case .auto: return nil
        case .daylight: return 5500
        case .cloudy: return 6500
        case .shade: return 7500
        case .tungsten: return 2850
        case .fluorescent: return 3800
        }
    }

    /// Presets set tint 0 (Adobe's own tints are on a different scale from the camera's).
    static let tint: Float = 0

    /// The preset the saved white balance is, or nil ("Custom", or Lock). `manual` and `auto` are the saved mode.
    static func matching(auto: Bool, manual: Bool, temperature: Float, tint: Float) -> WhiteBalancePreset? {
        if auto { return .auto }
        guard manual, abs(tint - Self.tint) < 0.5 else { return nil }
        return allCases.first { p in p.kelvin.map { abs($0 - temperature) < 0.5 } ?? false }
    }

    var shownName: LocalizedStringResource {
        switch self {
        case .auto: return LocalizedStringResource("Auto", comment: "White balance preset: the camera measures the light")
        case .daylight: return LocalizedStringResource("Daylight", comment: "White balance preset: sunlight, 5500 K")
        case .cloudy: return LocalizedStringResource("Cloudy", comment: "White balance preset: overcast sky, 6500 K")
        case .shade: return LocalizedStringResource("Shade", comment: "White balance preset: in the shade, 7500 K")
        case .tungsten: return LocalizedStringResource("Tungsten", comment: "White balance preset: light bulbs, 2850 K")
        case .fluorescent: return LocalizedStringResource("Fluorescent", comment: "White balance preset: fluorescent tubes, 3800 K")
        }
    }

    /// The always-on log line for a preset chosen or left (actual values; gains as asked and as given to the camera).
    static func logLine(preset: WhiteBalancePreset?, temperature: Float, tint: Float,
                        asked: (Float, Float, Float)?, given: (Float, Float, Float)?, source: String) -> String {
        func g(_ v: (Float, Float, Float)?) -> String {
            guard let v else { return "-" }
            return String(format: "%.3f/%.3f/%.3f", v.0, v.1, v.2)
        }
        let name = preset?.rawValue ?? "custom"
        if preset == .auto { return "white balance preset auto (\(source)) [WB_PRESET]" }
        return String(format: "white balance preset %@ %.0f K tint %.0f gains asked %@ given %@ (%@) [WB_PRESET]",
                      name, temperature, tint, g(asked), g(given), source)
    }
}
