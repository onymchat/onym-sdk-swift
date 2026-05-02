# OnymSDK

Swift wrapper around the per-type plonk FFI staticlibs from
[`onym-contracts`](https://github.com/onymchat/onym-contracts) — bake
verifying keys, generate TurboPlonk proofs, hash with Poseidon, sign
Nostr events. Idiomatic `throws -> Data` API on top of a stable C ABI.

```
                  ARCHITECTURE
                  ════════════

   ┌────────────────────────────────────────────┐
   │   Your iOS / macOS app                     │
   └────────────────────┬───────────────────────┘
                        │   import OnymSDK
                        ▼
   ┌────────────────────────────────────────────┐
   │   OnymSDK.{Common, Anarchy, OneOnOne,      │
   │            Tyranny}                        │
   │                                            │
   │   throws -> Data       (Swift)             │
   └────────────────────┬───────────────────────┘
                        │   COnymFFI module
                        ▼
   ┌────────────────────────────────────────────┐
   │   25 onym_* C functions   (header)         │
   └────────────────────┬───────────────────────┘
                        │   ld -lonym_sep_*_ffi
                        ▼
   ┌────────────────────────────────────────────┐
   │  4 staticlibs (Rust)                       │
   │                                            │
   │   libonym_sep_common_ffi.a    (~28 MB)     │
   │   libonym_sep_anarchy_ffi.a   (~27 MB)     │
   │   libonym_sep_oneonone_ffi.a  (~27 MB)     │
   │   libonym_sep_tyranny_ffi.a   (~27 MB)     │
   │                                            │
   │   (built from External/onym-contracts/     │
   │    plonk/sep-*-ffi by                      │
   │    scripts/build-host-libs.sh)             │
   └────────────────────────────────────────────┘
```

## What's exposed

| Namespace        | Functions                                                              |
|------------------|------------------------------------------------------------------------|
| `Common`         | `leafHash`, `publicKey`, `merkleRoot`, `sha256Commitment`,             |
|                  | `poseidonCommitment`, `parsePlonkProof`, `nostrDerivePublicKey`,       |
|                  | `nostrSignEventId`, `nostrVerifyEventSignature`                        |
| `Anarchy`        | `bakeMembershipVK`, `bakeUpdateVK`, `pinnedMembershipVKSha256Hex`,     |
|                  | `pinnedUpdateVKSha256Hex`, `proveMembership`, `proveUpdate`            |
| `OneOnOne`       | `bakeCreateVK`, `proveCreate`                                          |
| `Tyranny`        | `bakeCreateVK`, `bakeUpdateVK`, `pinnedCreateVKSha256Hex`,             |
|                  | `pinnedUpdateVKSha256Hex`, `proveCreate`, `proveUpdate`                |

= **25 functions** (≈ 1:1 with the 25 underlying FFI symbols).

For the full ABI contract — byte encoding, depth tiers, witness shape,
public-input concat layouts — see the per-crate READMEs upstream:

- [`sep-common-ffi/README.md`](https://github.com/onymchat/onym-contracts/blob/main/plonk/sep-common-ffi/README.md)
- [`sep-anarchy-ffi/README.md`](https://github.com/onymchat/onym-contracts/blob/main/plonk/sep-anarchy-ffi/README.md)
- [`sep-oneonone-ffi/README.md`](https://github.com/onymchat/onym-contracts/blob/main/plonk/sep-oneonone-ffi/README.md)
- [`sep-tyranny-ffi/README.md`](https://github.com/onymchat/onym-contracts/blob/main/plonk/sep-tyranny-ffi/README.md)

`sep-democracy-ffi` and `sep-oligarchy-ffi` are intentionally not in
this SDK — their K-of-N quorum witnesses can't be safely surfaced via
mobile FFI without a quorum-model redesign. See
[onym-contracts#26](https://github.com/onymchat/onym-contracts/issues/26).

## Quick start

```swift
import OnymSDK

// 1. Build the visible member tree state (off-chain, public-ish).
let memberSecretKeys: [Data] = ...   // each 32 BE Fr
var leaves = Data()
for sk in memberSecretKeys {
    leaves.append(try OnymSDK.Common.leafHash(secretKey: sk))
}

// 2. Bake the per-tier membership VK (pin in your contract).
let vk = try OnymSDK.Anarchy.bakeMembershipVK(depth: 5)

// 3. Prove membership locally.
let mySk = memberSecretKeys[3]
let result = try OnymSDK.Anarchy.proveMembership(
    depth: 5,
    memberLeafHashes: leaves,
    proverSecretKey: mySk,
    proverIndex: 3,
    epoch: 0,
    salt: Data(repeating: 0xEE, count: 32)
)
// result.proof       — 1601-byte uncompressed plonk proof
// result.commitment  — 32 BE Fr (the public-input commitment)

// Ship (proof, commitment) to the SEP-Anarchy Soroban contract.
```

Errors are surfaced as `OnymError` with the verbatim message from the
underlying FFI — already names the offending parameter, expected
length, etc.

## Install (consume from another Swift package)

Add this to your consumer's `Package.swift`:

```swift
.package(url: "https://github.com/onymchat/onym-sdk-swift.git", from: "0.0.1"),
```

The released tag pins a `.binaryTarget` pointing at a pre-built
`OnymFFI.xcframework` attached to the matching GitHub Release —
SwiftPM downloads it at resolve time, so consumers don't need Rust,
the submodule, or any cross-compile toolchain.

## Build (development)

```sh
git submodule update --init --recursive
./scripts/build-host-libs.sh     # cargo build the 4 .a files (~30s cold, fast cached)
swift test --configuration release
```

The host build is enough for `swift test`, `swift build`, and Xcode
development against the SDK. For cross-compiling the four FFI
staticlibs to all Apple targets and packaging them as a single
`OnymFFI.xcframework`:

```sh
./scripts/build-xcframework.sh   # writes build/OnymFFI.xcframework
```

This is what `.github/workflows/release.yml` invokes when cutting a
release. To cut a release manually:

```sh
gh workflow run Release -f tag=v0.0.1
```

## Versioning

Two layers move independently:

- **Swift API (this repo)**: `OnymSDK.version` — bump when the public
  Swift surface changes.
- **FFI ABI (onym-contracts submodule)**: pinned to a specific commit;
  bump the submodule SHA + this README when the C ABI changes.

The per-type Soroban contracts (sep-anarchy, sep-tyranny, sep-oneonone)
have their own release cycles in `onym-contracts`.

## Layout

```
.
├── Package.swift
├── Sources/
│   ├── COnymFFI/
│   │   ├── module.modulemap     ← single-header umbrella
│   │   └── include/COnymFFI.h   ← declares onym_byte_buffer_t once
│   └── OnymSDK/
│       ├── OnymSDK.swift        ← package-level docs
│       ├── OnymError.swift      ← single error type
│       ├── Internal.swift       ← FFI call shape adapters
│       ├── Common.swift         ← 9 shared primitives
│       ├── Anarchy.swift        ← 6 anarchy fns
│       ├── OneOnOne.swift       ← 2 oneonone fns
│       └── Tyranny.swift        ← 6 tyranny fns
├── Tests/OnymSDKTests/
├── rust/
│   └── onym-ffi-umbrella/       ← fat-LTO staticlib that pulls the four
│                                  sep-*-ffi crates into one libonym_ffi.a
│                                  for shipping (~9 MB/arch vs ~109 MB
│                                  if libtool-merging the four standalone
│                                  staticlibs)
├── scripts/
│   ├── build-host-libs.sh       ← cargo build → build/host/*.a (dev loop)
│   ├── build-xcframework.sh     ← umbrella + lipo + create-xcframework
│   ├── validate-xcframework.sh  ← pre-tag gate: nm symbol-presence per
│   │                              slice + swift build a scratch consumer
│   └── package-release.sh       ← zip xcframework, checksum, gen Package.release.swift
├── .github/workflows/
│   ├── ci.yml                   ← PR/push: build-host-libs + swift test
│   └── release.yml              ← workflow_dispatch: tag-only release w/ xcframework
├── External/
│   └── onym-contracts/          ← submodule
└── build/host/                  ← gitignored, populated by build-host-libs.sh
```

## License

MIT — see `LICENSE`.
