# Universal Download Manager

[![Verify UDM](https://github.com/ThiruvarankanM/universal-download-manager/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/ThiruvarankanM/universal-download-manager/actions/workflows/verify.yml)

[Download for Mac, Windows or Linux](https://github.com/ThiruvarankanM/universal-download-manager/releases/tag/v0.6.0) · [Quick start](QUICKSTART.md) · [Test report](docs/v0.6.0.md)

UDM 0.6.0 pairs a SwiftUI macOS app with a Rust transfer engine. Paste or drop a direct HTTP(S) link, review a batch, or choose a file from a public GitHub release. Set one bandwidth budget for the queue, schedule downloads, pause on constrained networks and verify files against expected SHA-256 values.

The DMG contains a locally signed Mac app, optional unpacked Chromium and Firefox extensions and an embedded Safari development extension with a bookmarklet fallback. macOS may block a downloaded copy because this build lacks Apple notarization. The Mac app targets Apple Silicon and macOS 14 or later. Testing was on one Mac.

The Mac beta adds selective recovery when replacing a link with a trusted digest, a public Hugging Face model picker and optional media export using local tools. [Windows x64 and Linux x64 / ARM64 prototypes](apps/portable/README.md) use the same Rust engine.

The browser picker finds likely files, separates media streams, filters by type and sends selected links for a single review. UDM can check a link's headers on request, skip duplicates and sort downloads into folders by type.

Version 0.6.0 can recheck a completed file and repair a verified download into a separate copy. Its opt-in update checker verifies signed release digests before offering a download. Installation is manual.

## Desktop installers

- **Windows x64** — Run UDM-Windows-x64-Setup.exe to install for your account. The installer includes Python and Tk. It is unsigned and Windows may display a warning. Remove it from Installed apps.
- **Debian-based Linux** — Choose x64 for amd64 or arm64 for aarch64. From the download folder run `sudo apt install ./UDM-Linux-x64.deb` or `sudo apt install ./UDM-Linux-arm64.deb`. Launch Universal Download Manager from the application menu or run `udm-desktop`. Remove it with `sudo apt remove universal-download-manager`.
- **Portable archives** — See [client requirements and profile locations](apps/portable/README.md). Uninstalling the packages leaves user data in place.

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
cargo build --locked --features crash-tests
python3 tests/crash.py target/debug/udm
python3 tests/throughput.py target/release/udm 5 100
python3 tests/throughput.py target/release/udm 5 2048 --fast-only
```

The build places the app and disk image in dist. The smoke test launches a separate app against a temporary profile. The budget test serves five concurrent files over loopback for just over one minute.

## Implementation and plans

The executable in engine/ supports a standalone get command and a private serve protocol. The Mac app starts one helper process and exchanges JSON over pipes. SQLite holds the queue and range journal. A separate local key encrypts source URLs. See [storage limitations](QUICKSTART.md#local-data).

The following documents describe the design and longer-term goals. Use the [beta report](docs/v0.6.0.md) to distinguish tested functionality from planned changes.

- [Product scope](docs/product.md)
- [Architecture](docs/architecture.md)
- [Roadmap](docs/roadmap.md)
- [Validation protocol](docs/validation.md)
- [Market research](docs/research/market.md)
- [Engineering sources](docs/research/engineering.md)
