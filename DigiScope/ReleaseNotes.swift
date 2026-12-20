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
