import XCTest
@testable import JLPTData
@testable import JLPTDomain

final class DTOMapperTests: XCTestCase {
    func testN4NullReadingsAndIDsSurviveDecodeAndMapping() throws {
        let fixtureURL = try XCTUnwrap(Bundle.module.url(forResource: "n4-null-reading", withExtension: "json", subdirectory: "Fixtures"))
        let data = try Data(contentsOf: fixtureURL)
        let response = try JSONDecoder().decode(DeckResponseDTO.self, from: data)
        let deck = try XCTUnwrap(DTOMapper.deck(response))

        XCTAssertEqual(deck.words.map(\.sourceID), ["l%US3Ov|)s", "k(j]!OR1gM"])
        XCTAssertNil(deck.words[0].reading)
        XCTAssertNil(deck.words[1].reading)
    }
}
