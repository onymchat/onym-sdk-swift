// swift-tools-version: 5.9
//
// OnymSDK — Swift wrapper around the per-type plonk FFI staticlibs
// shipped from onym-contracts/plonk/sep-*-ffi.
//
// Layout:
//
//   COnymFFI    : .systemLibrary that exposes the four C headers from
//                 the onym-contracts submodule via a single module.modulemap
//   OnymSDK     : Swift API on top, statically links the four .a files
//                 staged at build/host/ by scripts/build-host-libs.sh
//
// Build sequence (host development / `swift test`):
//
//   git submodule update --init --recursive
//   ./scripts/build-host-libs.sh
//   swift test
//
// XCFramework cross-compilation for shipping to iOS apps lives in
// scripts/build-xcframework.sh (separate distribution path).

import PackageDescription

let package = Package(
    name: "OnymSDK",
    platforms: [
        .macOS(.v13),
        .iOS(.v17),
    ],
    products: [
        .library(name: "OnymSDK", targets: ["OnymSDK"]),
    ],
    dependencies: [],
    targets: [
        // COnymFFI: a single C module that imports all four FFI headers
        // from the onym-contracts submodule. The module.modulemap uses
        // relative `header` paths to reach into External/onym-contracts.
        .systemLibrary(
            name: "COnymFFI",
            path: "Sources/COnymFFI"
        ),
        // OnymSDK: the Swift API surface. Idiomatic wrappers around the
        // C ABI, owns OnymBuffer / OnymError, exposes Common, Anarchy,
        // OneOnOne, Tyranny namespaces.
        //
        // Linker flags assume scripts/build-host-libs.sh has staged the
        // four staticlibs under build/host/. SwiftPM invokes the linker
        // from the package root, so the relative -L path resolves there.
        .target(
            name: "OnymSDK",
            dependencies: ["COnymFFI"],
            path: "Sources/OnymSDK",
            linkerSettings: [
                .unsafeFlags([
                    "-L./build/host",
                    "-lonym_sep_common_ffi",
                    "-lonym_sep_anarchy_ffi",
                    "-lonym_sep_oneonone_ffi",
                    "-lonym_sep_tyranny_ffi",
                ]),
            ]
        ),
        .testTarget(
            name: "OnymSDKTests",
            dependencies: ["OnymSDK"],
            path: "Tests/OnymSDKTests"
        ),
    ]
)
