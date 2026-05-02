import COnymFFI
import Foundation

/// The SEP-OneOnOne contract type — single-tier (depth=5) two-party
/// founding circuit. Group is immutable post-create (no update path).
///
/// Both parties' secret keys appear in the witness by design — the
/// founding ceremony IS when both keys are present in one place. The
/// FFI rejects `secretKey0 == secretKey1` to prevent one-person "1v1"
/// groups.
///
/// The returned commitment is bit-identical to a depth-5 membership
/// commitment over the same `(root, epoch=0, salt)` triple, so 1v1
/// groups remain membership-verifiable later under the shared
/// `Anarchy.bakeMembershipVK(depth: 5)` VK.
public enum OneOnOne {

    public struct CreateProof {
        /// 1601-byte uncompressed plonk proof.
        public let proof: Data
        /// 32 BE Fr (the public-input commitment).
        public let commitment: Data
    }

    /// Bake the depth-5 oneonone-create VK. Output: 3002 bytes.
    public static func bakeCreateVK() throws -> Data {
        try ffiBuffer { out, err in
            onym_oneonone_bake_create_vk(out, err)
        }
    }

    /// Generate a TurboPlonk oneonone-create proof.
    ///
    /// - Parameters:
    ///   - secretKey0, secretKey1: 32 BE Fr each. Must differ.
    ///   - salt: 32 bytes; LE-mod-r in-circuit.
    public static func proveCreate(
        secretKey0: Data,
        secretKey1: Data,
        salt: Data
    ) throws -> CreateProof {
        let (proof, commitment) = try ffiTwoBuffers { proofOut, commitOut, err in
            withInput(secretKey0) { sk0Ptr, sk0Len in
                withInput(secretKey1) { sk1Ptr, sk1Len in
                    withInput(salt) { saltPtr, saltLen in
                        onym_oneonone_prove_create(
                            sk0Ptr, sk0Len,
                            sk1Ptr, sk1Len,
                            saltPtr, saltLen,
                            proofOut, commitOut, err
                        )
                    }
                }
            }
        }
        return CreateProof(proof: proof, commitment: commitment)
    }
}
