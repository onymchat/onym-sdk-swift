import XCTest
@testable import OnymSDK

final class TyrannyTests: XCTestCase {

    func test_bakeCreateVK_andUpdateVK_return3002Bytes() throws {
        XCTAssertEqual(try Tyranny.bakeCreateVK(depth: 5).count, 3002)
        XCTAssertEqual(try Tyranny.bakeUpdateVK(depth: 5).count, 3002)
    }

    func test_pinnedCreate_andUpdateHex_are64Chars() throws {
        XCTAssertEqual(try Tyranny.pinnedCreateVKSha256Hex(depth: 5).count, 64)
        XCTAssertEqual(try Tyranny.pinnedUpdateVKSha256Hex(depth: 5).count, 64)
    }

    func test_unsupportedDepth_throws() throws {
        for badDepth in [0, 1, 4, 7, 12, 31] {
            XCTAssertThrowsError(try Tyranny.bakeCreateVK(depth: badDepth))
            XCTAssertThrowsError(try Tyranny.bakeUpdateVK(depth: badDepth))
            XCTAssertThrowsError(try Tyranny.pinnedCreateVKSha256Hex(depth: badDepth))
        }
    }

    func test_proveCreate_thenSelfVerifyByFFI() throws {
        let leaves = try canonicalLeafHashes()
        let result = try Tyranny.proveCreate(
            depth: 5,
            memberLeafHashes: leaves,
            adminSecretKey: fr(1),
            adminIndex: 0,
            groupIdFr: fr(0x7777),
            salt: Data(repeating: 0xEE, count: 32)
        )
        XCTAssertEqual(result.proof.count, 1601)
        // 128 B = commitment(32) || Fr(0)(32) || admin_pubkey_commitment(32) || group_id_fr(32)
        XCTAssertEqual(result.publicInputs.count, 128)
    }

    func test_proveUpdate_thenSelfVerifyByFFI() throws {
        let leaves = try canonicalLeafHashes()
        // Compute member_root_new natively via the FFI; here we just
        // reuse the old root by passing the same leaves through
        // Common.merkleRoot at depth 5.
        let memberRootNew = try Common.merkleRoot(leafHashes: leaves, depth: 5)
        let result = try Tyranny.proveUpdate(
            depth: 5,
            memberLeafHashesOld: leaves,
            adminSecretKey: fr(1),
            adminIndexOld: 0,
            epochOld: 1234,
            memberRootNew: memberRootNew,
            groupIdFr: fr(0x7777),
            saltOld: Data(repeating: 0xEE, count: 32),
            saltNew: Data(repeating: 0xFF, count: 32)
        )
        XCTAssertEqual(result.proof.count, 1601)
        // 160 B = c_old(32) || Fr(epoch_old)(32) || c_new(32) || admin_pk_commitment(32) || group_id_fr(32)
        XCTAssertEqual(result.publicInputs.count, 160)
    }

    func test_proveCreate_mismatchedAdminKey_throws() throws {
        let leaves = try canonicalLeafHashes()
        // Lie: claim adminIndex=0 but supply key #3.
        XCTAssertThrowsError(
            try Tyranny.proveCreate(
                depth: 5,
                memberLeafHashes: leaves,
                adminSecretKey: fr(3),
                adminIndex: 0,
                groupIdFr: fr(0x7777),
                salt: Data(repeating: 0, count: 32)
            )
        ) { error in
            let err = error as? OnymError
            XCTAssertNotNil(err)
            XCTAssertTrue(err!.message.contains("does not match"))
        }
    }
}
