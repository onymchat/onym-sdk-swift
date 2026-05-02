//! Umbrella staticlib that pulls in the four `onym-contracts/plonk/sep-*-ffi`
//! crates as Rust path dependencies and re-exposes their 25
//! `#[no_mangle] pub extern "C" fn onym_*` symbols through one fat-LTO
//! pass.
//!
//! Why this exists: each per-type FFI crate's standalone staticlib
//! carries its own copy of jellyfish + arkworks (~27 MB after fat LTO
//! inside the crate). `libtool -static`-merging the four into one
//! xcframework slice is ~109 MB per arch because libtool concatenates
//! object files rather than dedupes. With this umbrella consuming the
//! four as rlibs and emitting a single staticlib, cargo's fat LTO
//! across the dep graph dedupes shared monomorphizations and dead-
//! code-strips unused paths — the analogous shim in onym-sdk-kotlin
//! produces a 344 KB cdylib for the same symbol surface, so the size
//! win for SDK shims is roughly two orders of magnitude.
//!
//! The 25 onym_* exports survive Rust's dead-code analysis because
//! `_onym_ffi_keepalive` references them all and is itself exported
//! (`#[no_mangle] pub extern "C"`), making the function reachable from
//! the staticlib boundary and pulling its referents into the symbol
//! table. The function is never called from C — it is purely a dead-
//! code-elimination barrier.

use onym_sep_common_ffi   as common;
use onym_sep_anarchy_ffi  as anarchy;
use onym_sep_oneonone_ffi as oneonone;
use onym_sep_tyranny_ffi  as tyranny;

/// Dead-code-elimination barrier. Forces the linker to retain the 25
/// `onym_*` `#[no_mangle]` exports from the four sep-*-ffi crates by
/// taking each function's address. Returns the count (always 25) so
/// the array isn't elided as a write-only local.
///
/// Not part of the public C ABI — leading underscore + name not in
/// `Sources/COnymFFI/include/COnymFFI.h`. Safe to call from C if you
/// really want, returns 25.
#[no_mangle]
pub extern "C" fn _onym_ffi_keepalive() -> usize {
    let table: [usize; 25] = [
        // sep-common-ffi (11 symbols)
        common::onym_byte_buffer_free            as usize,
        common::onym_string_free                 as usize,
        common::onym_compute_leaf_hash           as usize,
        common::onym_compute_public_key          as usize,
        common::onym_compute_merkle_root         as usize,
        common::onym_compute_sha256_commitment   as usize,
        common::onym_compute_poseidon_commitment as usize,
        common::onym_parse_plonk_proof           as usize,
        common::onym_nostr_derive_public_key     as usize,
        common::onym_nostr_sign_event_id         as usize,
        common::onym_nostr_verify_event_signature as usize,
        // sep-anarchy-ffi (6 symbols)
        anarchy::onym_anarchy_bake_membership_vk           as usize,
        anarchy::onym_anarchy_bake_update_vk               as usize,
        anarchy::onym_anarchy_pinned_membership_vk_sha256_hex as usize,
        anarchy::onym_anarchy_pinned_update_vk_sha256_hex     as usize,
        anarchy::onym_anarchy_prove_membership             as usize,
        anarchy::onym_anarchy_prove_update                 as usize,
        // sep-oneonone-ffi (2 symbols)
        oneonone::onym_oneonone_bake_create_vk as usize,
        oneonone::onym_oneonone_prove_create   as usize,
        // sep-tyranny-ffi (6 symbols)
        tyranny::onym_tyranny_bake_create_vk             as usize,
        tyranny::onym_tyranny_bake_update_vk             as usize,
        tyranny::onym_tyranny_pinned_create_vk_sha256_hex as usize,
        tyranny::onym_tyranny_pinned_update_vk_sha256_hex as usize,
        tyranny::onym_tyranny_prove_create               as usize,
        tyranny::onym_tyranny_prove_update               as usize,
    ];
    // Volatile read prevents fat LTO from reasoning the array away
    // entirely (its values are address-taken, but the array itself
    // could otherwise be elided).
    let mut acc: usize = 0;
    for ptr in &table {
        acc = acc.wrapping_add(unsafe { core::ptr::read_volatile(ptr) });
    }
    // Return the count — `acc` is just compute the optimizer can't
    // prove away. The caller uses the return value to keep the call
    // site itself live.
    let _ = acc;
    table.len()
}
