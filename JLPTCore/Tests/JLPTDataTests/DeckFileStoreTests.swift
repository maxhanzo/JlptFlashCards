import XCTest
@testable import JLPTData
@testable import JLPTDomain

final class DeckFileStoreTests: XCTestCase {
    func testN4FixtureSurvivesSaveAndReload() throws {
        let dataURL = try XCTUnwrap(Bundle.module.url(forResource: "n4-null-reading", withExtension: "json", subdirectory: "Fixtures"))
        let response = try JSONDecoder().decode(DeckResponseDTO.self, from: Data(contentsOf: dataURL))
        let deck = try XCTUnwrap(DTOMapper.deck(response))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = DeckFileStore(directoryURL: directory)

        let write = expectation(description: "write")
        var writeError: Error?
        let writeCancellable = store.writeDeck(deck).sink(receiveCompletion: { completion in
            if case .failure(let error) = completion { writeError = error }
            write.fulfill()
        }, receiveValue: { _ in })
        wait(for: [write], timeout: 2)
        withExtendedLifetime(writeCancellable) {}
        XCTAssertNil(writeError)

        let read = expectation(description: "read")
        var loaded: SavedDeck?
        var readError: Error?
        let readCancellable = store.readDeck(level: .n4).sink(receiveCompletion: { completion in
            if case .failure(let error) = completion { readError = error }
            read.fulfill()
        }, receiveValue: { loaded = $0 })
        wait(for: [read], timeout: 2)
        withExtendedLifetime(readCancellable) {}
        XCTAssertNil(readError)
        XCTAssertEqual(loaded?.words.map(\.sourceID), ["l%US3Ov|)s", "k(j]!OR1gM"])
        XCTAssertTrue(loaded?.words.allSatisfy { $0.reading == nil } == true)
    }

    func testInvalidReplacementLeavesPreviousDeckReadable() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = DeckFileStore(directoryURL: directory)
        let oldDeck = SavedDeck(level: .n1, words: [VocabularyWord(sourceID: "old", writtenForm: "古い", reading: nil, englishMeaning: "old")])
        let invalidDeck = SavedDeck(level: .n1, words: [])

        let writeExpectation = expectation(description: "old deck write")
        let writeCancellable = store.writeDeck(oldDeck).sink(receiveCompletion: { _ in writeExpectation.fulfill() }, receiveValue: { _ in })
        wait(for: [writeExpectation], timeout: 2)
        withExtendedLifetime(writeCancellable) {}

        let replacementExpectation = expectation(description: "replacement failure")
        let replacementCancellable = store.writeDeck(invalidDeck).sink(receiveCompletion: { completion in
            if case .failure = completion { replacementExpectation.fulfill() }
        }, receiveValue: { _ in XCTFail("invalid deck must not replace the old deck") })
        wait(for: [replacementExpectation], timeout: 2)
        withExtendedLifetime(replacementCancellable) {}

        let readExpectation = expectation(description: "old deck read")
        var loaded: SavedDeck?
        let readCancellable = store.readDeck(level: .n1).sink(receiveCompletion: { _ in readExpectation.fulfill() }, receiveValue: { loaded = $0 })
        wait(for: [readExpectation], timeout: 2)
        withExtendedLifetime(readCancellable) {}
        XCTAssertEqual(loaded?.words.first?.sourceID, "old")
    }
}
