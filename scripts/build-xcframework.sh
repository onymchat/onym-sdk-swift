#!/bin/sh
# Cross-compile the four FFI staticlibs to Apple targets and bundle as
# a single XCFramework for shipping in the OnymSDK Swift Package via a
# .binaryTarget.
#
# Usage:
#   ./scripts/build-xcframework.sh [--out-dir DIR]
#
# Inputs:
#   External/onym-contracts/plonk/sep-{common,anarchy,oneonone,tyranny}-ffi
#   Sources/COnymFFI/include/COnymFFI.h    (umbrella header)
#
# Output:
#   <out-dir>/OnymFFI.xcframework
#
# Layout strategy: the umbrella COnymFFI.h declares all 25 symbols
# against a shared `onym_byte_buffer_t` typedef, so we libtool-merge
# the four per-crate staticlibs into a single libOnymFFI.a per
# architecture. Result: one XCFramework, one .binaryTarget, one
# linker line for the consumer. Rust mangles the shared dep symbols
# (ark-bls12-381, jellyfish) with the parent crate's hash so the
# four .a files do not collide on merge.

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

CONTRACTS_ROOT="$REPO_ROOT/External/onym-contracts"
if [ ! -d "$CONTRACTS_ROOT/plonk" ]; then
    echo "expected onym-contracts submodule at $CONTRACTS_ROOT" >&2
    echo "run: git submodule update --init --recursive" >&2
    exit 1
fi

HEADER_SRC="$REPO_ROOT/Sources/COnymFFI/include/COnymFFI.h"
[ -f "$HEADER_SRC" ] || { echo "missing umbrella header: $HEADER_SRC" >&2; exit 1; }

STAGING="$OUT_DIR/staging-xcf"
XCFRAMEWORK="$OUT_DIR/OnymFFI.xcframework"

CRATES="sep-common-ffi sep-anarchy-ffi sep-oneonone-ffi sep-tyranny-ffi"

TARGETS_MACOS="aarch64-apple-darwin x86_64-apple-darwin"
TARGETS_IOS_DEVICE="aarch64-apple-ios"
TARGETS_IOS_SIM="aarch64-apple-ios-sim x86_64-apple-ios"
ALL_TARGETS="$TARGETS_MACOS $TARGETS_IOS_DEVICE $TARGETS_IOS_SIM"

require_target() {
    target="$1"
    crate_dir="$2"
    # rustup respects per-dir rust-toolchain.toml; query+install scoped
    # to that toolchain by running from inside the crate dir.
    if ! ( cd "$crate_dir" && rustup target list --installed | grep -q "^${target}\$" ); then
        echo "==> Installing Rust target $target (toolchain pinned by $crate_dir)"
        ( cd "$crate_dir" && rustup target add "$target" )
    fi
}

build_target_for_crate() {
    target="$1"
    crate="$2"
    crate_dir="$CONTRACTS_ROOT/plonk/$crate"
    [ -d "$crate_dir" ] || { echo "missing FFI crate at $crate_dir" >&2; exit 1; }
    require_target "$target" "$crate_dir"
    echo "==> cargo build --release --target $target  ($crate)"
    ( cd "$crate_dir" && cargo build --release --target "$target" )
}

underscore() { echo "$1" | tr '-' '_'; }

# 1. Build all crates × all targets
rm -rf "$STAGING" "$XCFRAMEWORK"
mkdir -p "$STAGING"

for target in $ALL_TARGETS; do
    for crate in $CRATES; do
        build_target_for_crate "$target" "$crate"
    done
done

# 2. Per-target merge: libtool -static the four .a files into one libOnymFFI.a
for target in $ALL_TARGETS; do
    target_dir="$STAGING/$target"
    mkdir -p "$target_dir"
    inputs=""
    for crate in $CRATES; do
        u="$(underscore "$crate")"
        src="$CONTRACTS_ROOT/plonk/$crate/target/$target/release/libonym_${u}.a"
        if [ ! -f "$src" ]; then
            echo "missing staticlib: $src" >&2
            exit 1
        fi
        inputs="$inputs $src"
    done
    echo "==> libtool -static -> $target_dir/libOnymFFI.a"
    # shellcheck disable=SC2086
    libtool -static -o "$target_dir/libOnymFFI.a" $inputs
done

# 3. lipo per Apple platform slice
PLATFORMS_DIR="$STAGING/platforms"
mkdir -p "$PLATFORMS_DIR"

mkdir -p "$PLATFORMS_DIR/macos"
echo "==> lipo macOS universal (arm64 + x86_64)"
lipo -create \
    "$STAGING/aarch64-apple-darwin/libOnymFFI.a" \
    "$STAGING/x86_64-apple-darwin/libOnymFFI.a" \
    -output "$PLATFORMS_DIR/macos/libOnymFFI.a"

mkdir -p "$PLATFORMS_DIR/ios"
cp "$STAGING/aarch64-apple-ios/libOnymFFI.a" "$PLATFORMS_DIR/ios/libOnymFFI.a"

mkdir -p "$PLATFORMS_DIR/ios-sim"
echo "==> lipo iOS-sim universal (arm64 + x86_64)"
lipo -create \
    "$STAGING/aarch64-apple-ios-sim/libOnymFFI.a" \
    "$STAGING/x86_64-apple-ios/libOnymFFI.a" \
    -output "$PLATFORMS_DIR/ios-sim/libOnymFFI.a"

# 4. Stage headers — XCFramework wants a per-slice headers dir with
#    the umbrella + a module.modulemap so Swift sees `import COnymFFI`.
HEADERS_STAGE="$STAGING/headers"
mkdir -p "$HEADERS_STAGE"
cp "$HEADER_SRC" "$HEADERS_STAGE/COnymFFI.h"
cat > "$HEADERS_STAGE/module.modulemap" <<'EOF'
module COnymFFI {
    umbrella header "COnymFFI.h"
    export *
}
EOF

# 5. xcodebuild -create-xcframework
echo "==> xcodebuild -create-xcframework -> $XCFRAMEWORK"
xcodebuild -create-xcframework \
    -library "$PLATFORMS_DIR/macos/libOnymFFI.a"   -headers "$HEADERS_STAGE" \
    -library "$PLATFORMS_DIR/ios/libOnymFFI.a"     -headers "$HEADERS_STAGE" \
    -library "$PLATFORMS_DIR/ios-sim/libOnymFFI.a" -headers "$HEADERS_STAGE" \
    -output "$XCFRAMEWORK"

echo
echo "XCFramework built:"
echo "  $XCFRAMEWORK"
