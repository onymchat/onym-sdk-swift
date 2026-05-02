#!/bin/sh
# Build the four FFI staticlibs for the current host and stage them
# at a path SwiftPM's `unsafeFlags = -L ...` can find.
#
# Inputs : External/onym-contracts/plonk/sep-{common,anarchy,oneonone,tyranny}-ffi
# Outputs: build/host/libonym_sep_common_ffi.a   (and three more)
#
# Run before `swift build` / `swift test` / `xcodebuild`. Idempotent —
# cargo's incremental compile keeps repeat invocations cheap once the
# initial jellyfish build is cached.
#
# Production XCFramework builds (cross-compile to aarch64-apple-ios{,-sim}
# and lipo) live in scripts/build-xcframework.sh — that's the artifact
# distribution path for shipping the SDK to mobile apps. This script is
# the dev/test loop that feeds `swift test` on the host machine.

set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

CONTRACTS_ROOT="$REPO_ROOT/External/onym-contracts"
if [ ! -d "$CONTRACTS_ROOT/plonk" ]; then
    echo "expected onym-contracts submodule at $CONTRACTS_ROOT" >&2
    echo "run: git submodule update --init --recursive" >&2
    exit 1
fi

PROFILE="release"
CARGO_FLAGS="--release"
if [ "${1:-}" = "--debug" ]; then
    PROFILE="debug"
    CARGO_FLAGS=""
fi

OUT_DIR="$REPO_ROOT/build/host"
mkdir -p "$OUT_DIR"

CRATES="sep-common-ffi sep-anarchy-ffi sep-oneonone-ffi sep-tyranny-ffi"
for crate in $CRATES; do
    crate_dir="$CONTRACTS_ROOT/plonk/$crate"
    if [ ! -d "$crate_dir" ]; then
        echo "missing FFI crate at $crate_dir" >&2
        exit 1
    fi
    echo "==> Building $crate ($PROFILE)"
    ( cd "$crate_dir" && cargo build $CARGO_FLAGS )
    # cargo emits the staticlib at target/<profile>/deps/libonym_<crate>.a
    # (with hyphens converted to underscores in the lib name); under
    # target/<profile>/ there's also a libonym_<crate>.a, but the deps/
    # version is the one with the predictable filename across all
    # cargo workspaces.
    underscore_crate="$(echo "$crate" | tr '-' '_')"
    src="$crate_dir/target/$PROFILE/libonym_${underscore_crate}.a"
    if [ ! -f "$src" ]; then
        # Fall back to the deps/ copy.
        src="$crate_dir/target/$PROFILE/deps/libonym_${underscore_crate}.a"
    fi
    if [ ! -f "$src" ]; then
        echo "expected staticlib missing for $crate; cargo dropped:" >&2
        ls "$crate_dir/target/$PROFILE/" 2>&1 | head -10 >&2
        exit 1
    fi
    cp "$src" "$OUT_DIR/libonym_${underscore_crate}.a"
done

echo
echo "Staged staticlibs at $OUT_DIR:"
ls -lh "$OUT_DIR" | awk '$1 ~ /^-/ { print "  " $NF "  " $5 }'
