//
// File: DigiScope/ContentView.swift
// Description: Chooses between Camera mode (phone on the scope) and Remote mode (second phone).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
//

import SwiftUI

struct ContentView: View {
    @AppStorage("isRemoteMode") private var isRemoteMode = false
    @StateObject private var link = RemoteLink()

    var body: some View {
        if isRemoteMode {
            RemoteScreen(link: link) { isRemoteMode = false }
        } else {
            CameraScreen(link: link) { isRemoteMode = true }
        }
    }
}
