import Foundation

enum FixtureSupport {
    static func data(named name: String) throws -> Data {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try Data(contentsOf: repositoryRoot
            .appendingPathComponent("specs/001-deck-selection-offline/contracts")
            .appendingPathComponent(name))
    }
}
