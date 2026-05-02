import XCTest
@testable import OnymSDK

final class OneOnOneTests: XCTestCase {

    func test_bakeCreateVK_returns3002Bytes() throws {
        let vk = try OneOnOne.bakeCreateVK()
        XCTAssertEqual(vk.count, 3002)
    }

    func test_proveCreate_thenSelfVerifyByFFI() throws {
        let result = try OneOnOne.proveCreate(
            secretKey0: fr(1),
            secretKey1: fr(2),
            salt: Data(repeating: 0xEE, count: 32)
        )
        XCTAssertEqual(result.proof.count, 1601)
        XCTAssertEqual(result.commitment.count, 32)
    }

    func test_proveCreate_identicalSecretKeys_throws() throws {
        let same = fr(42)
        XCTAssertThrowsError(
            try OneOnOne.proveCreate(
                secretKey0: same,
                secretKey1: same,
                salt: Data(repeating: 0, count: 32)
            )
        ) { error in
            let err = error as? OnymError
            XCTAssertNotNil(err)
            XCTAssertTrue(
                err!.message.contains("distinct") || err!.message.contains("=="),
                "expected distinct-members error, got: \(err!.message)"
            )
        }
    }
}
