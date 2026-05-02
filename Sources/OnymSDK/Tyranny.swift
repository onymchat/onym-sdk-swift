import COnymFFI
import Foundation

/// The SEP-Tyranny contract type — single-admin per-group governance.
/// Only the pinned admin can advance state. Both create and update
/// circuits add admin binding (`admin_pubkey_commitment =
/// Poseidon(Poseidon(admin_sk), group_id_fr)`) on top of the shared
/// anarchy membership/update circuits; the per-group `groupIdFr`
/// scalar closes cross-group linkability.
///
/// Supported tiers: depth ∈ {5, 8, 11}.
public enum Tyranny {

    /// `(proof, publicInputs)` returned by `proveCreate`.
    /// publicInputs is 128 B = `commitment(32) || Fr(0)(32) ||
    /// admin_pubkey_commitment(32) || group_id_fr(32)`.
    public struct CreateProof {
        public let proof: Data
        public let publicInputs: Data
    }

    /// `(proof, publicInputs)` returned by `proveUpdate`.
    /// publicInputs is 160 B = `c_old(32) || Fr(epoch_old)(32) ||
    /// c_new(32) || admin_pubkey_commitment(32) || group_id_fr(32)`.
    public struct UpdateProof {
        public let proof: Data
        public let publicInputs: Data
    }

    // MARK: - Bake VK

    public static func bakeCreateVK(depth: Int) throws -> Data {
        try ffiBuffer { out, err in
            onym_tyranny_bake_create_vk(depth, out, err)
        }
    }

    public static func bakeUpdateVK(depth: Int) throws -> Data {
        try ffiBuffer { out, err in
            onym_tyranny_bake_update_vk(depth, out, err)
        }
    }

    // MARK: - Pinned VK SHA-256

    public static func pinnedCreateVKSha256Hex(depth: Int) throws -> String {
        let bytes = try ffiBuffer { out, err in
            onym_tyranny_pinned_create_vk_sha256_hex(depth, out, err)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    public static func pinnedUpdateVKSha256Hex(depth: Int) throws -> String {
        let bytes = try ffiBuffer { out, err in
            onym_tyranny_pinned_update_vk_sha256_hex(depth, out, err)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    // MARK: - Prove

    /// Generate a TurboPlonk tyranny-create proof.
    ///
    /// - Parameters:
    ///   - depth: 5, 8, or 11.
    ///   - memberLeafHashes: packed 32 BE Fr per member.
    ///   - adminSecretKey: admin's own 32 BE Fr (sanity-checked
    ///     against `memberLeafHashes[adminIndex]` by the FFI).
    ///   - adminIndex: admin's leaf position in the roster.
    ///   - groupIdFr: 32 BE Fr per-group binding scalar.
    ///   - salt: 32 bytes; LE-mod-r in-circuit.
    public static func proveCreate(
        depth: Int,
        memberLeafHashes: Data,
        adminSecretKey: Data,
        adminIndex: Int,
        groupIdFr: Data,
        salt: Data
    ) throws -> CreateProof {
        let (proof, publicInputs) = try ffiTwoBuffers { proofOut, piOut, err in
            withInput(memberLeafHashes) { leavesPtr, leavesLen in
                withInput(adminSecretKey) { adminPtr, adminLen in
                    withInput(groupIdFr) { gidPtr, gidLen in
                        withInput(salt) { saltPtr, saltLen in
                            onym_tyranny_prove_create(
                                depth,
                                leavesPtr, leavesLen,
                                adminPtr, adminLen,
                                adminIndex,
                                gidPtr, gidLen,
                                saltPtr, saltLen,
                                proofOut, piOut, err
                            )
                        }
                    }
                }
            }
        }
        return CreateProof(proof: proof, publicInputs: publicInputs)
    }

    /// Generate a TurboPlonk tyranny-update proof.
    ///
    /// - Parameters:
    ///   - memberRootNew: 32 BE Fr; new tree's root, supplied
    ///     directly because admin needn't know the full new roster
    ///     (binding-only).
    ///   - epochOld: only-epoch PI; new epoch is implicit
    ///     `epoch_old + 1`.
    public static func proveUpdate(
        depth: Int,
        memberLeafHashesOld: Data,
        adminSecretKey: Data,
        adminIndexOld: Int,
        epochOld: UInt64,
        memberRootNew: Data,
        groupIdFr: Data,
        saltOld: Data,
        saltNew: Data
    ) throws -> UpdateProof {
        let (proof, publicInputs) = try ffiTwoBuffers { proofOut, piOut, err in
            withInput(memberLeafHashesOld) { oldPtr, oldLen in
                withInput(adminSecretKey) { adminPtr, adminLen in
                    withInput(memberRootNew) { mrnPtr, mrnLen in
                        withInput(groupIdFr) { gidPtr, gidLen in
                            withInput(saltOld) { saltOldPtr, saltOldLen in
                                withInput(saltNew) { saltNewPtr, saltNewLen in
                                    onym_tyranny_prove_update(
                                        depth,
                                        oldPtr, oldLen,
                                        adminPtr, adminLen,
                                        adminIndexOld, epochOld,
                                        mrnPtr, mrnLen,
                                        gidPtr, gidLen,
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
        }
        return UpdateProof(proof: proof, publicInputs: publicInputs)
    }
}
