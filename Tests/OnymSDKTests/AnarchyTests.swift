import XCTest
@testable import OnymSDK

/// `swift test` runs in debug; even at depth=5 a single prove takes
/// ~30s in debug builds vs ~1s in release. Run individual prove
/// tests via `swift test --release` when iterating; the simpler
/// bake/pinned/error tests run fine in debug.
final class AnarchyTests: XCTestCase {

    // MARK: - Bake VK / pinned hex

    func test_bakeMembershipVK_returns3002Bytes() throws {
        let vk = try Anarchy.bakeMembershipVK(depth: 5)
        XCTAssertEqual(vk.count, 3002)
    }

    func test_bakeUpdateVK_returns3002Bytes() throws {
        let vk = try Anarchy.bakeUpdateVK(depth: 5)
        XCTAssertEqual(vk.count, 3002)
    }

    func test_pinnedMembershipVKSha256Hex_is64HexChars() throws {
        let hexStr = try Anarchy.pinnedMembershipVKSha256Hex(depth: 5)
        XCTAssertEqual(hexStr.count, 64)
        XCTAssertTrue(hexStr.allSatisfy { c in
            ("0"..."9").contains(c) || ("a"..."f").contains(c)
        })
    }

    func test_pinnedUpdateVKSha256Hex_isAvailable() throws {
        let hexStr = try Anarchy.pinnedUpdateVKSha256Hex(depth: 5)
        XCTAssertEqual(hexStr.count, 64)
    }

    // MARK: - Negative cases (cheap, no proving)

    func test_unsupportedDepth_throws() throws {
        for badDepth in [0, 1, 4, 6, 7, 9, 10, 12, 16, 31] {
            XCTAssertThrowsError(
                try Anarchy.bakeMembershipVK(depth: badDepth),
                "depth=\(badDepth) should be rejected"
            )
            XCTAssertThrowsError(
                try Anarchy.pinnedMembershipVKSha256Hex(depth: badDepth)
            )
        }
    }

    // MARK: - Prove (slow; release-build is much faster)

    func test_proveMembership_thenSelfVerifyByFFI() throws {
        let leaves = try canonicalLeafHashes()
        let proverIndex = 3
        let proverSk = fr(UInt64(proverIndex + 1)) // canonical: keys 1..=8

        let result = try Anarchy.proveMembership(
            depth: 5,
            memberLeafHashes: leaves,
            proverSecretKey: proverSk,
            proverIndex: proverIndex,
            epoch: 1234,
            salt: Data(repeating: 0xEE, count: 32)
        )
        XCTAssertEqual(result.proof.count, 1601)
        XCTAssertEqual(result.commitment.count, 32)
        // The FFI itself runs preprocess+prove+verify before returning;
        // a successful return means the proof verifies under the
        // freshly-baked VK. No external verify needed in Swift.
    }

    func test_proveUpdate_reuseOldRosterSentinel() throws {
        // Pass `nil` for the new roster — FFI uses the old roster as-is.
        let leaves = try canonicalLeafHashes()
        let proverIndex = 3
        let proverSk = fr(UInt64(proverIndex + 1))

        let result = try Anarchy.proveUpdate(
            depth: 5,
            memberLeafHashesOld: leaves,
            memberLeafHashesNew: nil,
            proverSecretKey: proverSk,
            proverIndexOld: proverIndex,
            epochOld: 1234,
            saltOld: Data(repeating: 0xEE, count: 32),
            saltNew: Data(repeating: 0xFF, count: 32)
        )
        XCTAssertEqual(result.proof.count, 1601)
        // 96 B = 3 × 32 BE Fr (c_old || Fr(epoch_old) || c_new).
        XCTAssertEqual(result.publicInputs.count, 96)
    }

    func test_proveMembership_mismatchedSecretKey_throws() throws {
        // Cheap negative — FFI rejects before invoking the prover.
        let leaves = try canonicalLeafHashes()
        // Lie: claim slot 3 but supply key #5.
        let wrongSk = fr(5)
        XCTAssertThrowsError(
            try Anarchy.proveMembership(
                depth: 5,
                memberLeafHashes: leaves,
                proverSecretKey: wrongSk,
                proverIndex: 3,
                epoch: 0,
                salt: Data(repeating: 0, count: 32)
            )
        ) { error in
            let err = error as? OnymError
            XCTAssertNotNil(err)
            XCTAssertTrue(err!.message.contains("does not match"))
        }
    }
}
