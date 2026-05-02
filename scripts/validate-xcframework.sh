#!/bin/sh
# Pre-tag gate: prove that build/OnymFFI.xcframework is actually
# consumable as a Swift Package binaryTarget before the release
# workflow tags it and pushes the artifact URL to GitHub.
#
# Usage:
#   ./scripts/validate-xcframework.sh [--out-dir DIR]
#
# Two checks (cheap; both fast):
#
#   1. Symbol presence — `nm -gU` each per-arch slice and assert the
#      25 onym_* C exports are all present. Catches dead-stripping,
#      LTO eliminating address-taken-but-not-called functions, and
#      mistakes in the umbrella crate's keep-alive table.
#
#   2. SwiftPM consume — write a scratch consumer Package.swift that
#      points a .binaryTarget at the absolute xcframework path, then
#      `swift build` the macOS slice. Catches header/module.modulemap
#      breakage (the iOS slices share the same header dir, so they
#      stand or fall together with the macOS slice on this front).
#
# Run after scripts/build-xcframework.sh, before the release commit
# is created.

set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

OUT_DIR="${REPO_ROOT}/build"
while [ $# -gt 0 ]; do
    case "$1" in
        --out-dir) OUT_DIR="$2"; shift 2 ;;
        *) echo "unknown arg: $1" >&2; exit 1 ;;
    esac
done

XCF="$OUT_DIR/OnymFFI.xcframework"
[ -d "$XCF" ] || { echo "expected xcframework at $XCF; run scripts/build-xcframework.sh first" >&2; exit 1; }

EXPECTED_SYMBOLS="
onym_byte_buffer_free
onym_string_free
onym_compute_leaf_hash
onym_compute_public_key
onym_compute_merkle_root
onym_compute_sha256_commitment
onym_compute_poseidon_commitment
onym_parse_plonk_proof
onym_nostr_derive_public_key
onym_nostr_sign_event_id
onym_nostr_verify_event_signature
onym_anarchy_bake_membership_vk
onym_anarchy_bake_update_vk
onym_anarchy_pinned_membership_vk_sha256_hex
onym_anarchy_pinned_update_vk_sha256_hex
onym_anarchy_prove_membership
onym_anarchy_prove_update
onym_oneonone_bake_create_vk
onym_oneonone_prove_create
onym_tyranny_bake_create_vk
onym_tyranny_bake_update_vk
onym_tyranny_pinned_create_vk_sha256_hex
onym_tyranny_pinned_update_vk_sha256_hex
onym_tyranny_prove_create
onym_tyranny_prove_update
"

echo "==> 1/2 symbol presence per slice"

# Discover the slice dirs from the xcframework's Info.plist names
# rather than hardcoding (xcodebuild picks names like
# `macos-arm64_x86_64`, `ios-arm64`, `ios-arm64_x86_64-simulator`).
SLICES="$(ls "$XCF" | grep -v Info.plist)"
[ -n "$SLICES" ] || { echo "no slices found under $XCF" >&2; exit 1; }

failures=0
for slice in $SLICES; do
    lib="$XCF/$slice/libonym_ffi.a"
    [ -f "$lib" ] || { echo "  $slice: missing libonym_ffi.a" >&2; failures=$((failures+1)); continue; }
    missing=""
    for sym in $EXPECTED_SYMBOLS; do
        # macho symbols are prefixed with `_`. nm -gU lists exported
        # defined symbols; -arch all walks every fat-arch slice.
        if ! nm -gU -arch all "$lib" 2>/dev/null | grep -qE "[[:space:]]_${sym}\$"; then
            missing="$missing $sym"
        fi
    done
    if [ -n "$missing" ]; then
        echo "  $slice: MISSING:$missing" >&2
        failures=$((failures+1))
    else
        size="$(du -h "$lib" | awk '{print $1}')"
        echo "  $slice: 25/25 onym_* symbols present  ($size)"
    fi
done

if [ "$failures" -gt 0 ]; then
    echo "symbol-presence check failed for $failures slice(s)" >&2
    exit 1
fi

echo
echo "==> 2/2 swift build against scratch consumer (macOS slice)"

PROBE_DIR="$OUT_DIR/probe"
rm -rf "$PROBE_DIR"
mkdir -p "$PROBE_DIR/Sources/Probe"

# SwiftPM rejects absolute paths in .binaryTarget(path:) — the path
# must be relative to the package root. Symlink the xcframework into
# the probe dir and reference it by its basename.
ln -s "$XCF" "$PROBE_DIR/$(basename "$XCF")"

cat > "$PROBE_DIR/Package.swift" <<EOF
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Probe",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "Probe", targets: ["Probe"])],
    targets: [
        .binaryTarget(
            name: "COnymFFI",
            path: "$(basename "$XCF")"
        ),
        .target(
            name: "Probe",
            dependencies: ["COnymFFI"]
        ),
    ]
)
EOF

cat > "$PROBE_DIR/Sources/Probe/Probe.swift" <<'EOF'
import COnymFFI

// Take the address of one C function from each per-type FFI surface.
// The compiler's ClangImporter has to parse COnymFFI.h and find each
// symbol's declaration to type-check the function-reference; this is
// the cheap proof that the umbrella header + module.modulemap inside
// the xcframework are well-formed.
public enum Probe {
    public static let common:   @convention(c) (onym_byte_buffer_t) -> Void = onym_byte_buffer_free
    public static let anarchy:  Any = onym_anarchy_bake_membership_vk
    public static let oneonone: Any = onym_oneonone_bake_create_vk
    public static let tyranny:  Any = onym_tyranny_bake_create_vk
}
EOF

( cd "$PROBE_DIR" && swift build --configuration release ) >/dev/null

echo "  swift build: ok ($PROBE_DIR)"
echo
echo "validate-xcframework: PASS"
