// Umbrella C header for COnymFFI — bridges Swift to the four FFI
// staticlibs in onym-contracts/plonk/sep-{common,anarchy,oneonone,
// tyranny}-ffi.
//
// The upstream headers each #include their own typedef of
// `onym_byte_buffer_t`. Clang's module compiler treats those four
// typedefs as distinct types (even though the layout is identical),
// rejecting the multi-header import with `typedef redefinition`. So
// this umbrella defines `onym_byte_buffer_t` ONCE and re-declares the
// 25 FFI symbols with the shared type — link-time semantics are
// unchanged because the .a files were compiled against the same
// #[repr(C)] struct.
//
// Function signatures here are kept in lockstep with:
//   External/onym-contracts/plonk/sep-common-ffi/include/onym_common_ffi.h
//   External/onym-contracts/plonk/sep-anarchy-ffi/include/onym_anarchy_ffi.h
//   External/onym-contracts/plonk/sep-oneonone-ffi/include/onym_oneonone_ffi.h
//   External/onym-contracts/plonk/sep-tyranny-ffi/include/onym_tyranny_ffi.h
//
// Drift between this umbrella and the upstream .h files is caught at
// link time (mismatched signatures = unresolved symbols).

#ifndef ONYM_SDK_COMBINED_FFI_H
#define ONYM_SDK_COMBINED_FFI_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// ===========================================================================
// Shared byte-buffer ABI (defined ONCE; used by every onym_* function)
// ===========================================================================

typedef struct onym_byte_buffer_t {
    uint8_t *ptr;
    size_t len;
} onym_byte_buffer_t;

void onym_byte_buffer_free(onym_byte_buffer_t buffer);
void onym_string_free(char *ptr);

// ===========================================================================
// sep-common-ffi (9 hashing / commitment / parser / nostr functions)
// ===========================================================================

bool onym_compute_leaf_hash(const uint8_t *secret_key_ptr,
                            size_t secret_key_len,
                            onym_byte_buffer_t *out_leaf_hash,
                            char **out_error);

bool onym_compute_public_key(const uint8_t *secret_key_ptr,
                             size_t secret_key_len,
                             onym_byte_buffer_t *out_public_key,
                             char **out_error);

bool onym_compute_merkle_root(const uint8_t *leaf_hashes_ptr,
                              size_t leaf_hashes_len,
                              size_t depth,
                              onym_byte_buffer_t *out_root,
                              char **out_error);

bool onym_compute_sha256_commitment(const uint8_t *poseidon_root_ptr,
                                    size_t poseidon_root_len,
                                    uint64_t epoch,
                                    const uint8_t *salt_ptr,
                                    size_t salt_len,
                                    onym_byte_buffer_t *out_commitment,
                                    char **out_error);

bool onym_compute_poseidon_commitment(const uint8_t *poseidon_root_ptr,
                                      size_t poseidon_root_len,
                                      uint64_t epoch,
                                      const uint8_t *salt_ptr,
                                      size_t salt_len,
                                      onym_byte_buffer_t *out_commitment,
                                      char **out_error);

bool onym_parse_plonk_proof(const uint8_t *proof_ptr,
                            size_t proof_len,
                            onym_byte_buffer_t *out_components_concat,
                            char **out_error);

bool onym_nostr_derive_public_key(const uint8_t *secret_key_ptr,
                                  size_t secret_key_len,
                                  onym_byte_buffer_t *out_public_key,
                                  char **out_error);

bool onym_nostr_sign_event_id(const uint8_t *secret_key_ptr,
                              size_t secret_key_len,
                              const uint8_t *event_id_ptr,
                              size_t event_id_len,
                              onym_byte_buffer_t *out_signature,
                              char **out_error);

bool onym_nostr_verify_event_signature(const uint8_t *public_key_ptr,
                                       size_t public_key_len,
                                       const uint8_t *event_id_ptr,
                                       size_t event_id_len,
                                       const uint8_t *signature_ptr,
                                       size_t signature_len,
                                       char **out_error);

// ===========================================================================
// sep-anarchy-ffi (6 functions)
// ===========================================================================

bool onym_anarchy_bake_membership_vk(size_t depth,
                                     onym_byte_buffer_t *out_vk,
                                     char **out_error);

bool onym_anarchy_bake_update_vk(size_t depth,
                                 onym_byte_buffer_t *out_vk,
                                 char **out_error);

bool onym_anarchy_pinned_membership_vk_sha256_hex(size_t depth,
                                                  onym_byte_buffer_t *out_hex,
                                                  char **out_error);

bool onym_anarchy_pinned_update_vk_sha256_hex(size_t depth,
                                              onym_byte_buffer_t *out_hex,
                                              char **out_error);

bool onym_anarchy_prove_membership(size_t depth,
                                   const uint8_t *member_leaf_hashes_ptr,
                                   size_t member_leaf_hashes_len,
                                   const uint8_t *prover_secret_key_ptr,
                                   size_t prover_secret_key_len,
                                   size_t prover_index,
                                   uint64_t epoch,
                                   const uint8_t *salt_ptr,
                                   size_t salt_len,
                                   onym_byte_buffer_t *out_proof,
                                   onym_byte_buffer_t *out_commitment,
                                   char **out_error);

bool onym_anarchy_prove_update(size_t depth,
                               const uint8_t *member_leaf_hashes_old_ptr,
                               size_t member_leaf_hashes_old_len,
                               const uint8_t *member_leaf_hashes_new_ptr,
                               size_t member_leaf_hashes_new_len,
                               const uint8_t *prover_secret_key_ptr,
                               size_t prover_secret_key_len,
                               size_t prover_index_old,
                               uint64_t epoch_old,
                               const uint8_t *salt_old_ptr,
                               size_t salt_old_len,
                               const uint8_t *salt_new_ptr,
                               size_t salt_new_len,
                               onym_byte_buffer_t *out_proof,
                               onym_byte_buffer_t *out_public_inputs,
                               char **out_error);

// ===========================================================================
// sep-oneonone-ffi (2 functions)
// ===========================================================================

bool onym_oneonone_bake_create_vk(onym_byte_buffer_t *out_vk,
                                  char **out_error);

bool onym_oneonone_prove_create(const uint8_t *secret_key_0_ptr,
                                size_t secret_key_0_len,
                                const uint8_t *secret_key_1_ptr,
                                size_t secret_key_1_len,
                                const uint8_t *salt_ptr,
                                size_t salt_len,
                                onym_byte_buffer_t *out_proof,
                                onym_byte_buffer_t *out_commitment,
                                char **out_error);

// ===========================================================================
// sep-tyranny-ffi (6 functions)
// ===========================================================================

bool onym_tyranny_bake_create_vk(size_t depth,
                                 onym_byte_buffer_t *out_vk,
                                 char **out_error);

bool onym_tyranny_bake_update_vk(size_t depth,
                                 onym_byte_buffer_t *out_vk,
                                 char **out_error);

bool onym_tyranny_pinned_create_vk_sha256_hex(size_t depth,
                                              onym_byte_buffer_t *out_hex,
                                              char **out_error);

bool onym_tyranny_pinned_update_vk_sha256_hex(size_t depth,
                                              onym_byte_buffer_t *out_hex,
                                              char **out_error);

bool onym_tyranny_prove_create(size_t depth,
                               const uint8_t *member_leaf_hashes_ptr,
                               size_t member_leaf_hashes_len,
                               const uint8_t *admin_secret_key_ptr,
                               size_t admin_secret_key_len,
                               size_t admin_index,
                               const uint8_t *group_id_fr_ptr,
                               size_t group_id_fr_len,
                               const uint8_t *salt_ptr,
                               size_t salt_len,
                               onym_byte_buffer_t *out_proof,
                               onym_byte_buffer_t *out_public_inputs,
                               char **out_error);

bool onym_tyranny_prove_update(size_t depth,
                               const uint8_t *member_leaf_hashes_old_ptr,
                               size_t member_leaf_hashes_old_len,
                               const uint8_t *admin_secret_key_ptr,
                               size_t admin_secret_key_len,
                               size_t admin_index_old,
                               uint64_t epoch_old,
                               const uint8_t *member_root_new_ptr,
                               size_t member_root_new_len,
                               const uint8_t *group_id_fr_ptr,
                               size_t group_id_fr_len,
                               const uint8_t *salt_old_ptr,
                               size_t salt_old_len,
                               const uint8_t *salt_new_ptr,
                               size_t salt_new_len,
                               onym_byte_buffer_t *out_proof,
                               onym_byte_buffer_t *out_public_inputs,
                               char **out_error);

#ifdef __cplusplus
}
#endif

#endif // ONYM_SDK_COMBINED_FFI_H
