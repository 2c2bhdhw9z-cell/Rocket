import XCTest
@testable import RocketCore

final class CatalogTests: XCTestCase {
    func testIdsOnlyModelListGetsPricesAndContextFromTheCatalog() {
        let body = Data(#"{"object":"list","data":[{"id":"claude-fable-5","object":"model"},{"id":"gpt-6-sol"},{"id":"some-new-model"}]}"#.utf8)
        let m = ModelCatalog.parse(body)
        XCTAssertEqual(m.first { $0.id == "claude-fable-5" }?.price?.output, 50)
        XCTAssertEqual(m.first { $0.id == "claude-fable-5" }?.contextLength, 1_000_000)
        XCTAssertEqual(m.first { $0.id == "gpt-6-sol" }?.price?.input, 2)
        XCTAssertNil(m.first { $0.id == "some-new-model" }?.price)
    }
}
