#!/bin/sh
# Cross-compile the umbrella Rust crate (rust/onym-ffi-umbrella) to all
# Apple targets and bundle as a single XCFramework for shipping in the
# OnymSDK Swift Package via a .binaryTarget.
#
# Usage:
#   ./scripts/build-xcframework.sh [--out-dir DIR]
#
# Inputs:
#   rust/onym-ffi-umbrella/                ← path-deps the four sep-*-ffi crates
#   External/onym-contracts/plonk/sep-*-ffi  (via the umbrella's deps)
#   Sources/COnymFFI/include/COnymFFI.h    (umbrella header for the C ABI)
#
# Output:
#   <out-dir>/OnymFFI.xcframework
#
# Why an umbrella crate (not libtool-merge of 4 standalone .a's): each
# per-type FFI crate's standalone staticlib carries its own copy of
# jellyfish + arkworks (~27 MB after fat LTO inside the crate). libtool
# concatenates rather than dedupes, so merging yields ~109 MB per arch.
# The umbrella crate consumes the four FFI crates as rlibs and emits
# one staticlib with a single fat-LTO pass — measured ~9 MB per arch on
# the host build, ~12x smaller. Every consumer of every release pays
# for SDK download size, so this matters.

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

UMBRELLA_DIR="$REPO_ROOT/rust/onym-ffi-umbrella"
[ -d "$UMBRELLA_DIR" ] || { echo "missing umbrella crate at $UMBRELLA_DIR" >&2; exit 1; }

HEADER_SRC="$REPO_ROOT/Sources/COnymFFI/include/COnymFFI.h"
[ -f "$HEADER_SRC" ] || { echo "missing umbrella header: $HEADER_SRC" >&2; exit 1; }

STAGING="$OUT_DIR/staging-xcf"
XCFRAMEWORK="$OUT_DIR/OnymFFI.xcframework"
LIB_NAME="libonym_ffi.a"

TARGETS_MACOS="aarch64-apple-darwin x86_64-apple-darwin"
TARGETS_IOS_DEVICE="aarch64-apple-ios"
TARGETS_IOS_SIM="aarch64-apple-ios-sim x86_64-apple-ios"
ALL_TARGETS="$TARGETS_MACOS $TARGETS_IOS_DEVICE $TARGETS_IOS_SIM"

require_target() {
    target="$1"
    # rustup respects the per-dir rust-toolchain.toml when invoked from
    # inside the crate dir — installs the target into the toolchain
    # pinned by rust/onym-ffi-umbrella/rust-toolchain.toml (1.88.0).
    if ! ( cd "$UMBRELLA_DIR" && rustup target list --installed | grep -q "^${target}\$" ); then
        echo "==> Installing Rust target $target (toolchain pinned by $UMBRELLA_DIR)"
        ( cd "$UMBRELLA_DIR" && rustup target add "$target" )
    fi
}

build_target() {
    target="$1"
    require_target "$target"
    echo "==> cargo build --release --target $target  (umbrella)"
    ( cd "$UMBRELLA_DIR" && cargo build --release --target "$target" )
}

# 1. Build umbrella for every Apple target (one cargo invocation each;
#    fat-LTO across the four sep-*-ffi rlibs happens inside the umbrella's
#    release profile — see rust/onym-ffi-umbrella/Cargo.toml).
rm -rf "$STAGING" "$XCFRAMEWORK"
mkdir -p "$STAGING"

for target in $ALL_TARGETS; do
    build_target "$target"
done

# 2. Stage per-arch artifacts for lipo.
for target in $ALL_TARGETS; do
    src="$UMBRELLA_DIR/target/$target/release/$LIB_NAME"
    [ -f "$src" ] || { echo "missing $src" >&2; exit 1; }
    target_dir="$STAGING/$target"
    mkdir -p "$target_dir"
    cp "$src" "$target_dir/$LIB_NAME"
done

# 3. lipo per Apple platform slice.
PLATFORMS_DIR="$STAGING/platforms"
mkdir -p "$PLATFORMS_DIR"

mkdir -p "$PLATFORMS_DIR/macos"
echo "==> lipo macOS universal (arm64 + x86_64)"
lipo -create \
    "$STAGING/aarch64-apple-darwin/$LIB_NAME" \
    "$STAGING/x86_64-apple-darwin/$LIB_NAME" \
    -output "$PLATFORMS_DIR/macos/$LIB_NAME"

mkdir -p "$PLATFORMS_DIR/ios"
cp "$STAGING/aarch64-apple-ios/$LIB_NAME" "$PLATFORMS_DIR/ios/$LIB_NAME"

mkdir -p "$PLATFORMS_DIR/ios-sim"
echo "==> lipo iOS-sim universal (arm64 + x86_64)"
lipo -create \
    "$STAGING/aarch64-apple-ios-sim/$LIB_NAME" \
    "$STAGING/x86_64-apple-ios/$LIB_NAME" \
    -output "$PLATFORMS_DIR/ios-sim/$LIB_NAME"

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
    -library "$PLATFORMS_DIR/macos/$LIB_NAME"   -headers "$HEADERS_STAGE" \
    -library "$PLATFORMS_DIR/ios/$LIB_NAME"     -headers "$HEADERS_STAGE" \
    -library "$PLATFORMS_DIR/ios-sim/$LIB_NAME" -headers "$HEADERS_STAGE" \
    -output "$XCFRAMEWORK"

echo
echo "XCFramework built:"
echo "  $XCFRAMEWORK"
du -sh "$XCFRAMEWORK" 2>/dev/null || true
