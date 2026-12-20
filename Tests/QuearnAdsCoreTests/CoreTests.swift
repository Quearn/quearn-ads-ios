import XCTest

final class CoreTests: XCTestCase {
    func testAll() async throws {
        try await CoreChecks.all()
        XCTAssertTrue(CoreChecks.failures.isEmpty, CoreChecks.failures.joined(separator: "; "))
    }
}
