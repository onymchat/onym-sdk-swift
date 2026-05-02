#!/bin/sh
# Cross-compile the four FFI staticlibs to Apple targets and bundle as
# an XCFramework for shipping in the OnymSDK Swift Package via a
# .binaryTarget.
#
# Status: NOT IMPLEMENTED. The host build (scripts/build-host-libs.sh)
# is enough for development on macOS — `swift test` and `swift build`
# both work against the host libonym_sep_*_ffi.a files. XCFramework
# packaging is the artifact pipeline for shipping to a real iOS app.
#
# When implemented, this script will:
#
#   1. For each crate in {sep-common,sep-anarchy,sep-oneonone,sep-tyranny}-ffi:
#      a. cargo build --release --target aarch64-apple-darwin
#      b. cargo build --release --target x86_64-apple-darwin
#      c. cargo build --release --target aarch64-apple-ios
#      d. cargo build --release --target aarch64-apple-ios-sim
#      e. cargo build --release --target x86_64-apple-ios   (if installed)
#   2. lipo macOS arm64+x86_64 → universal .a
#   3. lipo iOS sim arm64+x86_64 → universal .a
#   4. xcodebuild -create-xcframework with the three slices
#      (macOS-universal, iOS-device-arm64, iOS-sim-universal)
#   5. Combine four per-crate XCFrameworks into one OnymSDK.xcframework
#      (or ship four separate XCFrameworks — TBD per Package.swift
#      .binaryTarget structure).
#
# References:
#   - swift-mls had a working version at scripts/build-xcframework.sh
#     (in the deprecated stellar-mls repo); it's the closest existing
#     template.
#   - Each FFI crate's rust-toolchain.toml pins 1.88.0; rustup auto-
#     installs the cross-targets via `rustup target add`.

set -eu

echo "scripts/build-xcframework.sh — NOT IMPLEMENTED" >&2
echo "" >&2
echo "Host development uses scripts/build-host-libs.sh (works today)." >&2
echo "XCFramework cross-compile for shipping to iOS apps is a follow-up." >&2
exit 1
