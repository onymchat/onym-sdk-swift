import COnymFFI
import Foundation

/// The SEP-Anarchy contract type — single-signer membership groups.
/// Any member can advance the commitment by producing a TurboPlonk
/// membership / update proof from their own secret key.
///
/// Supported tiers: depth ∈ {5, 8, 11} (Small / Medium / Large).
public enum Anarchy {

    /// `(proof, commitment)` returned by `proveMembership`.
    public struct MembershipProof {
        /// 1601-byte uncompressed plonk proof.
        public let proof: Data
        /// 32 BE Fr — `Poseidon(Poseidon(root, epoch), salt_fr)`.
        public let commitment: Data
    }

    /// `(proof, publicInputs)` returned by `proveUpdate`. The
    /// publicInputs concat (96 bytes = 3 × 32 BE Fr) is exactly the
    /// vector the on-chain plonk verifier consumes:
    /// `c_old || Fr(epoch_old) || c_new`.
    public struct UpdateProof {
        public let proof: Data
        public let publicInputs: Data
    }

    // MARK: - Bake VK

    /// Bake the per-tier membership VK. Output: 3002-byte VK bytes.
    public static func bakeMembershipVK(depth: Int) throws -> Data {
        try ffiBuffer { out, err in
            onym_anarchy_bake_membership_vk(depth, out, err)
        }
    }

    /// Bake the per-tier update VK. Output: 3002-byte VK bytes.
    public static func bakeUpdateVK(depth: Int) throws -> Data {
        try ffiBuffer { out, err in
            onym_anarchy_bake_update_vk(depth, out, err)
        }
    }

    // MARK: - Pinned VK SHA-256

    /// 64-char ASCII hex of the prover's pinned membership-VK SHA-256
    /// for `depth`. Throws if `depth` is not a supported tier.
    public static func pinnedMembershipVKSha256Hex(depth: Int) throws -> String {
        let bytes = try ffiBuffer { out, err in
            onym_anarchy_pinned_membership_vk_sha256_hex(depth, out, err)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    public static func pinnedUpdateVKSha256Hex(depth: Int) throws -> String {
        let bytes = try ffiBuffer { out, err in
            onym_anarchy_pinned_update_vk_sha256_hex(depth, out, err)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    // MARK: - Prove

    /// Generate a TurboPlonk anarchy-membership proof.
    ///
    /// - Parameters:
    ///   - depth: 5, 8, or 11.
    ///   - memberLeafHashes: packed 32 BE Fr per member
    ///     (`Poseidon(member_sk)`), ≤ 2^depth entries.
    ///   - proverSecretKey: prover's own 32 BE Fr.
    ///   - proverIndex: prover's leaf position in the roster.
    ///   - epoch: group epoch (commitment-bound public input).
    ///   - salt: 32 bytes; LE-mod-r in-circuit.
    public static func proveMembership(
        depth: Int,
        memberLeafHashes: Data,
        proverSecretKey: Data,
        proverIndex: Int,
        epoch: UInt64,
        salt: Data
    ) throws -> MembershipProof {
        let (proof, commitment) = try ffiTwoBuffers { proofOut, commitOut, err in
            withInput(memberLeafHashes) { leavesPtr, leavesLen in
                withInput(proverSecretKey) { skPtr, skLen in
                    withInput(salt) { saltPtr, saltLen in
                        onym_anarchy_prove_membership(
                            depth,
                            leavesPtr, leavesLen,
                            skPtr, skLen,
                            proverIndex, epoch,
                            saltPtr, saltLen,
                            proofOut, commitOut, err
                        )
                    }
                }
            }
        }
        return MembershipProof(proof: proof, commitment: commitment)
    }

    /// Generate a TurboPlonk anarchy-update proof.
    ///
    /// - Parameters:
    ///   - depth: 5, 8, or 11.
    ///   - memberLeafHashesOld: old-tree leaf hashes.
    ///   - memberLeafHashesNew: new-tree leaf hashes. Pass `nil` to
    ///     reuse the old roster (no roster change). Mixed states
    ///     (NULL+nonzero, valid+zero) are rejected by the FFI.
    ///   - proverSecretKey: 32 BE Fr.
    ///   - proverIndexOld: prover's slot in the old roster.
    ///   - epochOld: only-epoch PI; new epoch is implicit
    ///     `epoch_old + 1`.
    public static func proveUpdate(
        depth: Int,
        memberLeafHashesOld: Data,
        memberLeafHashesNew: Data?,
        proverSecretKey: Data,
        proverIndexOld: Int,
        epochOld: UInt64,
        saltOld: Data,
        saltNew: Data
    ) throws -> UpdateProof {
        let (proof, publicInputs) = try ffiTwoBuffers { proofOut, piOut, err in
            withInput(memberLeafHashesOld) { oldPtr, oldLen in
                withOptionalInput(memberLeafHashesNew) { newPtr, newLen in
                    withInput(proverSecretKey) { skPtr, skLen in
                        withInput(saltOld) { saltOldPtr, saltOldLen in
                            withInput(saltNew) { saltNewPtr, saltNewLen in
                                onym_anarchy_prove_update(
                                    depth,
                                    oldPtr, oldLen,
                                    newPtr, newLen,
                                    skPtr, skLen,
                                    proverIndexOld, epochOld,
                                    saltOldPtr, saltOldLen,
                                    saltNewPtr, saltNewLen,
                                    proofOut, piOut, err
                                )
                            }
                        }
                    }
                }
            }
        }
        return UpdateProof(proof: proof, publicInputs: publicInputs)
    }
}
