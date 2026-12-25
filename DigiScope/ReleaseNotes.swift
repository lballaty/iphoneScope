// File: DigiScope/ReleaseNotes.swift
// Description: Loads the offline release history shown in About on each device.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Codex (iPhoneScope fleet lead)
// Created: 2026-12-20

import Foundation

struct ReleaseNotes: Decodable, Identifiable {
    let version: String
    let build: String
    let changes: [String]

    var id: String { "\(version) (\(build))" }

    static let history: [ReleaseNotes] = {
        guard let url = Bundle.main.url(forResource: "ReleaseNotes", withExtension: "plist"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? decode(data)) ?? []
    }()

    static func decode(_ data: Data) throws -> [ReleaseNotes] {
        try PropertyListDecoder().decode([ReleaseNotes].self, from: data)
    }
}
