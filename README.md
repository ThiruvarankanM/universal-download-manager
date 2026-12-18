# Universal Download Manager

[Download the Apple Silicon beta](https://github.com/ThiruvarankanM/universal-download-manager/releases/tag/v0.1.0) · [Quick start](QUICKSTART.md) · [Test report](docs/beta.md)

UDM 0.1.0 pairs a SwiftUI macOS app with a Rust transfer engine. Paste or drop a direct HTTP(S) link, review a batch, or choose a file from a public GitHub release. Set one bandwidth budget for the queue, schedule downloads, pause on constrained networks and verify files against expected SHA-256 values.

The DMG contains a locally signed Mac app, an optional unpacked Chromium helper and a Safari bookmarklet. macOS may block a downloaded copy because this build lacks Apple notarization. The Mac app targets Apple Silicon and macOS 14 or later. Testing was on one Mac.

## Build and verify

Install the pinned Rust toolchain, Apple command line tools with a recent Swift compiler, and Python 3. On Apple Silicon run the following from the repository root.

```sh
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo fmt --check
cargo test --locked
cargo clippy --locked --all-targets -- -D warnings
scripts/build-mac.sh
python3 tests/integration.py target/release/udm
python3 tests/budget.py target/release/udm
bash scripts/smoke.sh
scripts/package.sh
```

The build places the app and disk image in dist. The smoke test launches a separate app against a temporary profile. The budget test serves five concurrent files over loopback for just over one minute.

## Implementation and plans

The executable in engine/ supports a standalone get command and a private serve protocol. The Mac app starts one helper process and exchanges JSON over pipes. SQLite holds the queue and range journal. A separate local key encrypts source URLs. See [storage limitations](QUICKSTART.md#local-data).

The following documents describe the design and longer-term goals. Use the [beta report](docs/beta.md) to distinguish tested functionality from planned changes.

- [Product scope](docs/product.md)
- [Architecture](docs/architecture.md)
- [Roadmap](docs/roadmap.md)
- [Validation protocol](docs/validation.md)
- [Market research](docs/research/market.md)
- [Engineering sources](docs/research/engineering.md)
