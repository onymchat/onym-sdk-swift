import XCTest
@testable import OnymSDK

final class CommonTests: XCTestCase {

    func test_leafHash_isDeterministic_and32Bytes() throws {
        let a = try Common.leafHash(secretKey: fr(7))
        let b = try Common.leafHash(secretKey: fr(7))
        XCTAssertEqual(a.count, 32)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, try Common.leafHash(secretKey: fr(8)))
    }

    func test_publicKey_is48BytesAndDeterministic() throws {
        let a = try Common.publicKey(secretKey: fr(42))
        let b = try Common.publicKey(secretKey: fr(42))
        XCTAssertEqual(a.count, 48)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, try Common.publicKey(secretKey: fr(43)))
    }

    func test_merkleRoot_padsAndIsDeterministic() throws {
        // 3 leaves at depth 5 (capacity 32). Padding leaves are
        // Fr::ZERO, root depends only on leaves[0..3] in their fixed
        // positions.
        let leaves = try canonicalLeafHashes().prefix(3 * 32)
        let root = try Common.merkleRoot(leafHashes: Data(leaves), depth: 5)
        XCTAssertEqual(root.count, 32)
        XCTAssertEqual(root, try Common.merkleRoot(leafHashes: Data(leaves), depth: 5))
    }

    func test_sha256Commitment_matchesNativeFormula() throws {
        // SHA256(root || epoch_BE8 || salt) — verifiable in plain Swift.
        let root = Data(repeating: 0xAA, count: 32)
        let salt = Data(repeating: 0xBB, count: 32)
        let epoch: UInt64 = 0x0102030405060708
        let commitment = try Common.sha256Commitment(
            poseidonRoot: root, epoch: epoch, salt: salt
        )
        XCTAssertEqual(commitment.count, 32)

        // Hand-roll the expected digest.
        var input = Data()
        input.append(root)
        var epochBE = epoch.bigEndian
        input.append(Data(bytes: &epochBE, count: 8))
        input.append(salt)
        var sha256 = SHA256Helper()
        let expected = sha256.digest(input)
        XCTAssertEqual(commitment, expected)
    }

    func test_poseidonCommitment_isDeterministic() throws {
        let root = try Common.leafHash(secretKey: fr(99))
        let salt = Data(repeating: 0x33, count: 32)
        let a = try Common.poseidonCommitment(poseidonRoot: root, epoch: 42, salt: salt)
        let b = try Common.poseidonCommitment(poseidonRoot: root, epoch: 42, salt: salt)
        XCTAssertEqual(a.count, 32)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, try Common.poseidonCommitment(
            poseidonRoot: root, epoch: 43, salt: salt
        ))
    }

    func test_nostrSignThenVerify_roundTrip() throws {
        let sk = Data(repeating: 0x42, count: 32)
        let pk = try Common.nostrDerivePublicKey(secretKey: sk)
        XCTAssertEqual(pk.count, 32)

        let eventId = Data(repeating: 0x55, count: 32)
        let sig = try Common.nostrSignEventId(secretKey: sk, eventId: eventId)
        XCTAssertEqual(sig.count, 64)

        // Valid signature verifies.
        XCTAssertNoThrow(try Common.nostrVerifyEventSignature(
            publicKey: pk, eventId: eventId, signature: sig
        ))

        // Tampered event id is rejected.
        var tampered = eventId
        tampered[0] ^= 0x01
        XCTAssertThrowsError(try Common.nostrVerifyEventSignature(
            publicKey: pk, eventId: tampered, signature: sig
        ))
    }

    func test_parsePlonkProof_strips_lengthPrefixes() throws {
        // Build a synthetic 1601-byte proof with distinctive byte
        // patterns per region; verify the slicer extracts the right
        // ranges. Mirrors the round-trip test in the FFI crate.
        var proof = Data(repeating: 0, count: 1601)
        for i in 8..<488 { proof[i] = 0x11 }
        for i in 488..<584 { proof[i] = 0x22 }
        for i in 592..<1072 { proof[i] = 0x33 }
        for i in 1072..<1168 { proof[i] = 0x44 }
        for i in 1168..<1264 { proof[i] = 0x55 }
        for i in 1272..<1432 { proof[i] = 0x66 }
        for i in 1440..<1568 { proof[i] = 0x77 }
        for i in 1568..<1600 { proof[i] = 0x88 }

        let parsed = try Common.parsePlonkProof(proof)
        XCTAssertEqual(parsed.count, 1568)
        XCTAssertTrue(parsed[0..<480].allSatisfy { $0 == 0x11 })
        XCTAssertTrue(parsed[480..<576].allSatisfy { $0 == 0x22 })
        XCTAssertTrue(parsed[576..<1056].allSatisfy { $0 == 0x33 })
        XCTAssertTrue(parsed[1056..<1152].allSatisfy { $0 == 0x44 })
        XCTAssertTrue(parsed[1152..<1248].allSatisfy { $0 == 0x55 })
        XCTAssertTrue(parsed[1248..<1408].allSatisfy { $0 == 0x66 })
        XCTAssertTrue(parsed[1408..<1536].allSatisfy { $0 == 0x77 })
        XCTAssertTrue(parsed[1536..<1568].allSatisfy { $0 == 0x88 })
    }

    func test_invalidSecretKeyLength_throws() throws {
        XCTAssertThrowsError(try Common.leafHash(secretKey: Data([0x01, 0x02]))) { error in
            guard let err = error as? OnymError else {
                return XCTFail("expected OnymError, got \(error)")
            }
            XCTAssertTrue(err.message.contains("secret_key"), "got: \(err.message)")
        }
    }
}

// Tiny SHA-256 wrapper using CryptoKit for hand-rolling expected
// commitment in the parity test. Avoids bringing in a third-party SHA
// dep just for one test assertion.
import CryptoKit

private struct SHA256Helper {
    func digest(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }
}
