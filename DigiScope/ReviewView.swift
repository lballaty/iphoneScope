//
// File: DigiScope/ReviewView.swift
// Description: On the remote phone: the last photo taken, as a whole or the centre at 100%
//              (one photo pixel per screen pixel) to check sharpness without touching the scope.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): light or dark appearance from the theme
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): background and dim text from the theme's roles
//

import SwiftUI

struct ReviewView: View {
    let review: ReviewImages
    let nightMode: Bool

    @State private var showCentre = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("View", selection: $showCentre) {
                    Text("Whole photo").tag(false)
                    Text("Centre 100%").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if showCentre {
                    // Drag to look around the full-resolution centre.
                    ScrollView([.horizontal, .vertical]) {
                        Image(uiImage: review.centre)
                            .resizable()
                            .frame(width: review.centre.size.width * review.centre.scale / displayScale,
                                   height: review.centre.size.height * review.centre.scale / displayScale)
                    }
                    .defaultScrollAnchor(.center)
                } else {
                    Image(uiImage: review.overview)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                Text("Taken \(review.received.formatted(date: .omitted, time: .standard)) · saved on the camera phone")
                    .font(.footnote)
                    .foregroundStyle(.themeDim)
                    .padding(.bottom, 8)
            }
            .background(Rectangle().fill(.themeBackground).ignoresSafeArea())
            .navigationTitle("Last photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .themeColorScheme()
        .nightMode(nightMode)
    }
}
