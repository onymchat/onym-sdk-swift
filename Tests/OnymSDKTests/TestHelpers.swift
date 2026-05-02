import Foundation
@testable import OnymSDK

/// 32-byte BE encoding of a small u64 — cheap way to build BLS12-381
/// Fr scalars in tests without bringing in arkworks. Larger u64 values
/// fit in the low 8 bytes; the high 24 bytes are zero.
func fr(_ value: UInt64) -> Data {
    var bytes = [UInt8](repeating: 0, count: 32)
    for i in 0..<8 {
        bytes[31 - i] = UInt8((value >> (i * 8)) & 0xFF)
    }
    return Data(bytes)
}

/// 32 BE Fr leaf hashes for keys 1..=8, packed. Mirrors the canonical
/// witness shape used by the prover crate's round-trip tests so an
/// FFI proof produced here verifies under the same baked VK.
///
/// Computed by calling `Common.leafHash` on each secret key — i.e. via
/// the FFI itself rather than re-implementing Poseidon in Swift.
func canonicalLeafHashes() throws -> Data {
    var packed = Data()
    packed.reserveCapacity(8 * 32)
    for sk in (1...8).map(UInt64.init) {
        let leaf = try Common.leafHash(secretKey: fr(sk))
        precondition(leaf.count == 32)
        packed.append(leaf)
    }
    return packed
}

/// Convenience: hex-encode bytes for assertion failure messages.
func hex(_ data: Data) -> String {
    data.map { String(format: "%02x", $0) }.joined()
}
