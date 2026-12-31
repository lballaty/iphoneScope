//
// File: DigiScope/HoldIconTurn.swift
// Description: No scope: the camera screen's icons and short labels turn with the phone's hold so they stay readable,
//              while the layout stays put, as in Apple's Camera (Design/Phone-Hold.md item 5). The camera screen puts the
//              turn (CameraModel.iconTurn: 0 in Scope, PhoneHold.iconTurn in No scope) into the environment; a control
//              marked .turnsWithHold() turns by it. The remote never sets it, so the shared Shoot panel there stays
//              upright. rotationEffect changes neither layout nor touch areas.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3)
// Created: 2026-12-31
//

import SwiftUI

private struct HoldIconTurnKey: EnvironmentKey {
    static let defaultValue: Double = 0
}

extension EnvironmentValues {
    /// The icons' turn in degrees (clockwise); 0 upright (Scope, the remote, a phone held upright).
    var holdIconTurn: Double {
        get { self[HoldIconTurnKey.self] }
        set { self[HoldIconTurnKey.self] = newValue }
    }
}

private struct TurnsWithHold: ViewModifier {
    @Environment(\.holdIconTurn) private var turn

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(turn))
            .animation(.easeInOut(duration: 0.25), value: turn)
    }
}

extension View {
    /// Turns this icon or short label with the camera phone's hold (No scope only; the layout does not change).
    func turnsWithHold() -> some View { modifier(TurnsWithHold()) }
}
