import COnymFFI
import Foundation

/// Shared primitives used across all sep-* per-type APIs. Wraps
/// `sep-common-ffi`: Poseidon hashing, BLS12-381 G1 pubkey derivation,
/// native Merkle root, sha256 + poseidon commitment, plonk proof
/// component slicer, and BIP340 (Nostr) secp256k1 schnorr.
///
/// All inputs / outputs are `Data` — see each function's doc for the
/// exact byte shape (BE vs LE, expected length).
public enum Common {

    // MARK: - Hashing

    /// Poseidon leaf hash `Poseidon(sk_fr)`.
    ///
    /// - Parameter secretKey: 32 BE bytes (BLS12-381 Fr scalar).
    /// - Returns: 32 BE bytes (the leaf hash, suitable as a member
    ///   leaf in any sep-* Poseidon Merkle tree).
    public static func leafHash(secretKey: Data) throws -> Data {
        try ffiBuffer { out, err in
            withInput(secretKey) { ptr, len in
                onym_compute_leaf_hash(ptr, len, out, err)
            }
        }
    }

    /// BLS12-381 G1 compressed public key `[sk] · G`.
    ///
    /// - Parameter secretKey: 32 BE bytes.
    /// - Returns: 48 bytes (arkworks compressed G1Affine).
    public static func publicKey(secretKey: Data) throws -> Data {
        try ffiBuffer { out, err in
            withInput(secretKey) { ptr, len in
                onym_compute_public_key(ptr, len, out, err)
            }
        }
    }

    /// Poseidon Merkle root over `leafHashes` padded with `Fr::ZERO`
    /// to a complete tree of `depth`.
    ///
    /// - Parameters:
    ///   - leafHashes: tightly-packed 32 BE Fr scalars (length must
    ///     be a multiple of 32, ≤ 2^depth scalars).
    ///   - depth: tree depth.
    /// - Returns: 32 BE Fr (the root).
    public static func merkleRoot(leafHashes: Data, depth: Int) throws -> Data {
        try ffiBuffer { out, err in
            withInput(leafHashes) { ptr, len in
                onym_compute_merkle_root(ptr, len, depth, out, err)
            }
        }
    }

    // MARK: - Commitments

    /// Legacy v1 SHA-256 commitment: `SHA256(root || epoch_BE8 || salt)`.
    ///
    /// For clients still talking to v1 sep-xxxx Soroban contracts.
    ///
    /// - Returns: 32 bytes.
    public static func sha256Commitment(
        poseidonRoot: Data,
        epoch: UInt64,
        salt: Data
    ) throws -> Data {
        try ffiBuffer { out, err in
            withInput(poseidonRoot) { rootPtr, rootLen in
                withInput(salt) { saltPtr, saltLen in
                    onym_compute_sha256_commitment(
                        rootPtr, rootLen, epoch, saltPtr, saltLen, out, err
                    )
                }
            }
        }
    }

    /// Plonk-era 2-level commitment:
    /// `Poseidon(Poseidon(root_fr, Fr(epoch)), salt_fr)`
    /// where `salt_fr = Fr::from_le_bytes_mod_order(salt)`.
    ///
    /// - Parameter salt: must be 32 bytes; LE-mod-r in-circuit.
    /// - Returns: 32 BE Fr.
    public static func poseidonCommitment(
        poseidonRoot: Data,
        epoch: UInt64,
        salt: Data
    ) throws -> Data {
        try ffiBuffer { out, err in
            withInput(poseidonRoot) { rootPtr, rootLen in
                withInput(salt) { saltPtr, saltLen in
                    onym_compute_poseidon_commitment(
                        rootPtr, rootLen, epoch, saltPtr, saltLen, out, err
                    )
                }
            }
        }
    }

    // MARK: - Plonk proof slicer

    /// Strip the four `len()` u64 prefixes and trailing `plookup_proof:
    /// Option = None` byte from a 1601-byte uncompressed jf-plonk proof.
    ///
    /// - Returns: 1568-byte concat —
    ///   `wires(5×96) ++ prod_perm(96) ++ split_quot(5×96) ++
    ///   opening(96) ++ shifted_opening(96) ++ wires_evals(5×32) ++
    ///   wire_sigma_evals(4×32) ++ perm_next_eval(32)`.
    public static func parsePlonkProof(_ proof: Data) throws -> Data {
        try ffiBuffer { out, err in
            withInput(proof) { ptr, len in
                onym_parse_plonk_proof(ptr, len, out, err)
            }
        }
    }

    // MARK: - Nostr (BIP340 secp256k1 schnorr)

    /// 32-byte BIP340 x-only public key from a 32-byte secret.
    public static func nostrDerivePublicKey(secretKey: Data) throws -> Data {
        try ffiBuffer { out, err in
            withInput(secretKey) { ptr, len in
                onym_nostr_derive_public_key(ptr, len, out, err)
            }
        }
    }

    /// BIP340 Schnorr signature over a 32-byte event id.
    /// - Returns: 64 bytes.
    public static func nostrSignEventId(secretKey: Data, eventId: Data) throws -> Data {
        try ffiBuffer { out, err in
            withInput(secretKey) { skPtr, skLen in
                withInput(eventId) { idPtr, idLen in
                    onym_nostr_sign_event_id(skPtr, skLen, idPtr, idLen, out, err)
                }
            }
        }
    }

    /// Verify a BIP340 Schnorr signature over a 32-byte event id.
    /// Throws `OnymError` on invalid signature or malformed inputs.
    public static func nostrVerifyEventSignature(
        publicKey: Data,
        eventId: Data,
        signature: Data
    ) throws {
        try ffiCall { err in
            withInput(publicKey) { pkPtr, pkLen in
                withInput(eventId) { idPtr, idLen in
                    withInput(signature) { sigPtr, sigLen in
                        onym_nostr_verify_event_signature(
                            pkPtr, pkLen, idPtr, idLen, sigPtr, sigLen, err
                        )
                    }
                }
            }
        }
    }
}
