import Foundation

/// An error surfaced from the underlying onym FFI staticlib.
///
/// Every fallible C function writes a UTF-8 message into `out_error`
/// on failure. The Swift wrapper consumes that message, frees the
/// C-side allocation, and throws this type. `message` is verbatim
/// from the FFI — it usually names the offending parameter
/// (`"out_proof pointer was null"`, `"depth 7 is not a supported
/// tier"`, `"prover_secret_key does not match member_leaf_hashes[3]"`,
/// etc.) and is suitable for surfacing in a debugger or developer
/// log without further parsing.
public struct OnymError: Error, CustomStringConvertible {
    public let message: String

    public var description: String { "OnymError: \(message)" }

    @usableFromInline
    init(message: String) {
        self.message = message
    }
}
