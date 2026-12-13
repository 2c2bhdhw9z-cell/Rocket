import XCTest
@testable import RocketCore

final class PrepaidFuelTests: XCTestCase {
    func testNoBarUntilATopUpIsSeen() {
        var f = PrepaidFuel()
        XCTAssertNil(f.label)
        f.saw(49.19)
        XCTAssertNil(f.fraction)
        XCTAssertEqual(f.label, "$49.19")
        f.saw(47.00)
        XCTAssertNil(f.fraction)
        f.saw(147.00)                     // went up: a top-up
        XCTAssertEqual(f.fraction!, 1, accuracy: 0.0001)
        XCTAssertEqual(f.label, "$147.00 of $147.00")
        f.saw(73.50)
        XCTAssertEqual(f.fraction!, 0.5, accuracy: 0.0001)
        XCTAssertEqual(f.label, "$73.50 of $147.00")
    }
}
