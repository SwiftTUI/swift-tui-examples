# Compatibility policy

The 1.0.0 alpha uses exact SwiftTUI version requirements. Use
`1.0.0-alpha.11` for Core and `1.0.0-alpha.10` for the other SwiftTUI packages. APIs and package boundaries
can change between alphas. The policy below describes the 0.x line.

This repository versions independently. From 0.21.0 onward, supported contracts
remain source- and behavior-compatible until the next major version. Compatible
fixes use patch releases; compatible features use minor releases. A breaking
change requires a major release (1.0.0 for the current 0.x line), migration
guidance and release qualification. Deprecations retain declarations and behavior
through the current major line. The 0.21.0 floor remains protected across later
0.x minors; a new minor does not reset the compatibility baseline.

This promise covers supported public APIs and ratified SPI equally, including
Host, Testing and StyleFixtures where provided. It preserves signature-reachable
types, actor/Sendable and generic requirements, default witnesses, documented
behavior, and platform/toolchain minimums. Swift contracts cover source rebuilt
with the supported toolchain/platform set, not a cross-toolchain precompiled ABI.
Wire and WASM profiles remain separately named contracts. A minor release
must preserve existing clients of its supported profiles. Adding an optional
capability is compatible. Removing a required operation or changing its meaning
is a breaking change. Matching repository versions never establish compatibility.

Unratified implementation SPI, private engine inspection and explicitly experimental
tooling remain outside this promise. Their tests use the exact versions recorded
in committed lockfiles or an explicitly qualified coordination overlay. A manifest
range does not make these interfaces stable. Updating such tooling's lockfile
requires rerunning its tests and may require adapting that tooling.

Supported Swift sibling dependencies use `.upToNextMajor(from: "0.21.0")` (or a
later qualified floor): 0.21.0 inclusive through 1.0.0 exclusive. Each consumer
owns its minimum version and lockfile. Compatible provider releases require no
consumer release, synchronized version bump, or website update. Frozen release
fixtures, bundled distribution bytes and curated site inputs may retain exact
identities for reproducibility. They do not impose lockstep releases. The site
curates its own deployment tuple.

## Historical 0.21.0 release

This snapshot selects its runnable framework, library and Android inputs
explicitly. Reusable `csvui` and `mrkdwn` dependencies retain bounded SwiftPM
requirements. Terminal workspace and Gallery inspection tooling that relies on
unratified implementation interfaces remains experimental and exactly selected.
