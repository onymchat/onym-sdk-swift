/// OnymSDK — Swift wrapper around the per-type plonk FFI staticlibs
/// from `onym-contracts/plonk/sep-{common,anarchy,oneonone,tyranny}-ffi`.
///
/// Top-level enums are namespaces (no instances):
///
/// - ``Common`` — Poseidon hashing, BLS12-381 G1 pubkey, Merkle root,
///   sha256 / poseidon commitment, plonk proof slicer, BIP340 / Nostr.
/// - ``Anarchy`` — single-signer membership groups (any member
///   advances state).
/// - ``OneOnOne`` — single-tier two-party founding (depth=5; immutable
///   post-create).
/// - ``Tyranny`` — single-admin governance (only the pinned admin can
///   advance).
///
/// Errors are surfaced as ``OnymError`` with the verbatim message from
/// the underlying FFI (already includes the offending parameter name,
/// expected length, etc.).
///
/// Build prerequisites for host development / `swift test`:
///
/// ```sh
/// git submodule update --init --recursive
/// ./scripts/build-host-libs.sh
/// swift test
/// ```
///
/// XCFramework cross-compilation for shipping to iOS apps is in
/// `scripts/build-xcframework.sh`.
public enum OnymSDK {
    /// Semantic version of this SDK release. Bump when the public Swift
    /// API surface changes; FFI ABI changes (from the submodule) are
    /// tracked separately via the pinned commit.
    public static let version = "0.0.1"
}
