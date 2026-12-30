//
// File: Tools/WhiteBalance/WhiteBalancePresetCheck/main.swift
// Description: Checks DigiScope/WhiteBalancePreset.swift on a Mac (plan J7, Design/White-Balance-Presets.md): the kelvin
//              table (the same as Android's WbPreset); a preset read back from mode + kelvin + tint, and "Custom" once a
//              slider moves; Lock is never a preset; settings saved before presets existed (the stored JSON of
//              SavedCameraSettings: whiteBalance "Auto" / "Lock" / "Manual", temperature, tint) read correctly, and Scope
//              and No scope's own stored settings give their own preset; a preset's gains above the camera's maximum come
//              back inside it (WhiteBalanceGainLimits); the log line carries the values. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/WhiteBalancePresetCheck Tools/WhiteBalance/WhiteBalancePresetCheck/main.swift \
//                     DigiScope/WhiteBalancePreset.swift DigiScope/WhiteBalanceGainLimits.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J7)
// Created: 2026-12-30
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// 1. The table (Adobe Camera Raw / Lightroom presets; Android WbPreset must match).
let table: [WhiteBalancePreset: Float?] = [.auto: nil, .daylight: 5500, .cloudy: 6500, .shade: 7500,
                                           .tungsten: 2850, .fluorescent: 3800]
for p in WhiteBalancePreset.allCases {
    check("\(p.rawValue) kelvin", p.kelvin == table[p]!, "\(String(describing: p.kelvin))")
}
check("six presets, Auto first", WhiteBalancePreset.allCases.count == 6 && WhiteBalancePreset.allCases.first == .auto)
check("every kelvin inside the Temp slider (2500 … 10000) and on Android's 50 K grid",
      WhiteBalancePreset.allCases.compactMap(\.kelvin).allSatisfy { $0 >= 2500 && $0 <= 10000 && Int($0) % 50 == 0 })

// 2. Read back from the saved white balance.
for p in WhiteBalancePreset.allCases {
    let back: WhiteBalancePreset?
    if let k = p.kelvin {
        back = WhiteBalancePreset.matching(auto: false, manual: true, temperature: k, tint: WhiteBalancePreset.tint)
    } else {
        back = WhiteBalancePreset.matching(auto: true, manual: false, temperature: 4469, tint: 12)
    }
    check("\(p.rawValue) reads back as itself", back == p, "\(String(describing: back))")
}
check("Temp moved 50 K off Daylight is Custom",
      WhiteBalancePreset.matching(auto: false, manual: true, temperature: 5550, tint: 0) == nil)
check("Tint moved off 0 is Custom", WhiteBalancePreset.matching(auto: false, manual: true, temperature: 5500, tint: 3) == nil)
check("Lock at 5500 K is not Daylight", WhiteBalancePreset.matching(auto: false, manual: false, temperature: 5500, tint: 0) == nil)
check("a float a hair off still reads Daylight (slider rounding)",
      WhiteBalancePreset.matching(auto: false, manual: true, temperature: 5500.2, tint: -0.1) == .daylight)

// 3. Stored settings from before presets (SavedCameraSettings JSON in UserDefaults, per mode).
func preset(fromStored json: String) -> WhiteBalancePreset? {
    guard let o = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { return nil }
    let mode = o["whiteBalance"] as? String ?? "Auto"           // SavedCameraSettings' default is .auto
    let t = (o["temperature"] as? NSNumber)?.floatValue ?? 5500
    let ti = (o["tint"] as? NSNumber)?.floatValue ?? 0
    return WhiteBalancePreset.matching(auto: mode == "Auto", manual: mode == "Manual", temperature: t, tint: ti)
}
check("old: Manual 5500 K tint 0 reads Daylight", preset(fromStored: #"{"whiteBalance":"Manual","temperature":5500,"tint":0}"#) == .daylight)
check("old: Manual 4469 K reads Custom", preset(fromStored: #"{"whiteBalance":"Manual","temperature":4469,"tint":0}"#) == nil)
check("old: Lock reads no preset", preset(fromStored: #"{"whiteBalance":"Lock","temperature":5500,"tint":0}"#) == nil)
check("old: no white balance keys reads Auto", preset(fromStored: #"{"zoom":1}"#) == .auto)
let scope = #"{"whiteBalance":"Manual","temperature":2850,"tint":0}"#     // cameraSettings (Scope)
let noScope = #"{"whiteBalance":"Auto","temperature":5500,"tint":0}"#     // cameraSettings.noScope
check("Scope and No scope keep their own preset",
      preset(fromStored: scope) == .tungsten && preset(fromStored: noScope) == .auto)

// 4. Gains: a preset can ask more than the camera takes (Tungsten's blue on a camera with max 4.0).
let asked = (red: Float(1.0), green: Float(1.2), blue: Float(4.35))
let c = WhiteBalanceGainLimits.clamp(red: asked.red, green: asked.green, blue: asked.blue, maxGain: 4.0)
check("a preset's gain over the maximum is lowered to it", c.blue == 4.0 && c.adjusted, "\(c)")

// 5. Log line.
let line = WhiteBalancePreset.logLine(preset: .tungsten, temperature: 2850, tint: 0,
                                      asked: (asked.red, asked.green, asked.blue), given: (c.red, c.green, c.blue), source: "test")
check("log line names preset, kelvin, tint and both gains",
      line.contains("preset tungsten 2850 K tint 0") && line.contains("asked 1.000/1.200/4.350") &&
      line.contains("given 1.000/1.200/4.000") && line.hasSuffix("[WB_PRESET]"), line)
check("log line for Custom", WhiteBalancePreset.logLine(preset: nil, temperature: 4469, tint: 5, asked: nil, given: nil,
                                                         source: "x").contains("preset custom 4469 K tint 5"))

print(failures == 0 ? "WhiteBalancePresetCheck: all passed" : "WhiteBalancePresetCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
