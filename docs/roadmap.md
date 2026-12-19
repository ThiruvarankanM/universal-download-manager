# Implementation roadmap

> **0.5.0 public beta** — See the [measured results and limitations](v0.5.0.md), [CI runs](https://github.com/ThiruvarankanM/universal-download-manager/actions/workflows/verify.yml) and [0.1.0 baseline](beta.md). A partially delivered item remains unchecked.

| Milestone | Delivered so far | Remaining acceptance work |
| --- | --- | --- |
| M0 · 01–04 | Pinned Cargo workspace, CLI, CI matrix, SwiftUI app and process interface | Shared Rust library delivered in 0.4.0. Xcode project and strict Swift 6 testing. JSON pipes replaced planned UniFFI bindings |
| M1 · 05–09 | [Loopback recovery](../tests/integration.py), durable intervals, conditional resume, migration backups | [Crash checkpoints](../tests/crash.py) pass locally. Exhaustive intervals and physical power loss remain open |
| M2 · 10–13 | Per-host limit, job and queue caps, schedules, metered holds, [five-job test](../tests/budget.py) | [New loopback trials](results/0.4.0-loopback.jsonl) meet the 5% fast-source budget on one Mac. Network comparisons, priority fairness under change, sleep and clock tests |
| M3 · 14–19 | [Mac UI](../apps/macos), Keychain option, browser review, release and model selection, partial repair | Chromium batch and temporary Firefox handoffs tested. Live Safari extension, physical removable disks and VoiceOver testing remain open |
| M4 · 20–23 | Public beta downloads, signed update metadata, checksums, local upgrade and backup | Licensing review, signed distribution, rollback exercise, consented testers and stable launch |
| M5 · 24–27 | [Model paths](../tests/Providers.swift), [media fixtures](../tests/media.py), [portable clients](../apps/portable) | User comparisons, piece manifests, provider edge cases, native storage and broader validation of [Windows and Debian installers](../README.md#desktop-installers) |

Work top to bottom within each milestone. The IDs are project-local task references. Check a box only after linking evidence. This is a planning document, not a list of existing GitHub issues.

## M0 · Reproducible development environment

**Original environment inventory.** On the planning Mac, Swift 6.3.3 and Node 25.9.0 were on PATH. Cargo and rustc were unavailable. The active developer directory pointed at Command Line Tools and xcodebuild could not use full Xcode. This inventory describes one machine, not required versions.

- [x] **UDM-01** [Shared library](../engine/src/lib.rs) · [CLI and clean CI checks](https://github.com/ThiruvarankanM/universal-download-manager/actions/runs/50465089032). Prepare the Rust environment using [rustup](https://rustup.rs/) or a compatible existing installation. Record rustc -Vv and cargo -V, pin stable with rustfmt and Clippy. Create a Cargo workspace, core library and CLI. Commit the lockfile. Accept when a fresh checkout runs the CLI help and core tests with the lockfile.
- [x] **UDM-02** [Three-platform run](https://github.com/ThiruvarankanM/universal-download-manager/actions/runs/50452745234) · [Workflow](../.github/workflows/verify.yml). Configure CI for macOS, Windows and Linux. Run cargo fmt --all -- --check, cargo clippy --workspace --all-targets --locked -- -D warnings and cargo test --workspace --locked. Cache only dependencies. Use a Rust toolchain with Clippy and rustfmt. Require no signing credentials for pull requests. Accept when the same interval tests pass across all three.
- [ ] **UDM-03** Prepare [Xcode](https://developer.apple.com/xcode/), select the full developer directory and record xcodebuild -version. Create an empty macOS target. Confirm a local launch and unsigned CI build. This can proceed alongside the Rust work.
- [ ] **UDM-04** Build a tiny UniFFI library with one fake job, a typed error and a changing snapshot. Generate Swift bindings from a clean checkout. Test strict Swift 6, UI detach and shutdown. If async bindings fail, isolate synchronous calls on a dedicated executor. Record the chosen interface before expanding it.

**Exit** — Rust CI is green and Swift reads a Rust snapshot. Engine-only work can continue while Xcode is being prepared.

## M1 · First working download

- [ ] **UDM-05** Build a loopback fixture serving deterministic bytes, SHA-256, strong ETag, single ranges and request logs. Add switches for ignoring ranges, changing contents and terminating a response. Verify fixtures independently with curl and a system checksum tool.
- [ ] **UDM-06** Implement the interval set and state transitions first. Test empty files, adjacent and overlapping intervals, large offsets, duplicate responses and out-of-order completion.
- [ ] **UDM-07** Build one streaming GET through the CLI with bounded memory, an exclusive partial, status display, SHA-256 and collision-safe completion. Confirm normal, empty, unknown-size, cancelled and truncated responses.
- [ ] **UDM-08** Add SQLite migrations, job IDs and synchronized interval checkpoints. Restart by job ID. Reconcile missing partials and interrupted finalization.
- [ ] **UDM-09** Implement range validation and conditional resume. Pass tests R1–R5 in [validation](validation.md). Save sanitized request intervals and final hashes in the test report.

**Exit** — Demonstrate the 100 MiB interruption story in the README. A changed resource cannot produce a mixed file. No parallel speed work until this passes.

## M2 · Performance and queue control

- [ ] **UDM-10** Add bounded workers, disjoint ranges, per-origin limits and adaptive 1/2/4 request experiments. Keep a single-stream control. Record bytes, actual protocol and elapsed time.
- [ ] **UDM-11** Implement the global token bucket, per-job caps and fair scheduling. Verify five jobs under one budget and no starvation when a priority changes.
- [ ] **UDM-12** Add persisted queues, pause and cancel, retry deadlines, schedule windows and constrained-network holds. Test sleep, wake, manual pause, clock changes and throttling.
- [ ] **UDM-13** Benchmark unrestricted and throttled origins using the [comparison protocol](validation.md#competitor-comparisons). Include recovery traffic and five-job limits. Record regressions, choose provisional defaults and retain an off switch for parallelism.

**Exit** — Meet B1–B3 or document a narrower default and repeat the tests. Preserve M1 correctness.

## M3 · Mac application and browsers

Start the browser prototype after UDM-04 and UDM-07 to expose packaging problems early.

- [ ] **UDM-14** Connect the real engine through UniFFI. Add a link, list jobs, pause, resume and cancel. Restore state after reopening and verify explicit Quit behavior.
- [ ] **UDM-15** Build the library, batch review, queue editor, inspector and Needs Attention view from the [product brief](product.md). Test keyboard-only operation, VoiceOver, large text and both appearances.
- [ ] **UDM-16** Add Keychain integration, destination access, removable storage recovery, menu-bar controls, notifications, Dock progress and Finder reveal. Verify quarantine and no accidental execution.
- [ ] **UDM-17** Define a versioned TypeScript handoff and test Chrome native messaging plus Safari app messaging. Use one request ID per intentional action. Check lost replies, app-closed launch, invalid messages and unavailable native host.
- [ ] **UDM-18** Ship explicit Send to UDM in Safari and Chrome with installation diagnostics. Verify a clean installation and uninstall. Leave POST, blob and unsupported authenticated requests in the browser.
- [ ] **UDM-19** Add safe link replacement, explicit expected SHA-256 and optional public GitHub release lookup. Test missing digest and provider limits. Defer the provider if it delays recovery tests.

**Exit** — Complete all three product stories on a second Mac, including the browser fallback and a real removable disk.

## M4 · Private beta to stable Mac release

- [ ] **UDM-20** Run the full validation matrix. Review dependency licenses, bundle contents, update trust, redaction, sandbox choices and browser permissions. Identify supported OS, architectures and browsers from actual runs.
- [ ] **UDM-21** Build a signed, hardened and notarized DMG. Check fresh install, upgrade, database backup, failed migration and uninstall. Test signed updates before enabling an updater. Keep release secrets out of the repo.
- [ ] **UDM-22** Invite a small opt-in test group after approval. With consent, run the paired recovery exercise in [validation](validation.md#competitor-comparisons). Record the current tool, failed handoffs, mistaken verification judgments and reasons to switch or stay. Address data loss, silent corruption, privacy leaks and repeated crashes before expanding the beta.
- [ ] **UDM-23** Publish compatibility, limitations, measured results, support guidance and release notes after release approval. Rehearse rollback. No unsupported speed claims.

**Exit** — The release checklist passes. Document open nonblocking defects and the rollback build.

## M5 onward · Expansion by evidence

- [ ] **UDM-24** Rank the [candidate experiments](product.md#how-we-will-decide-what-to-add) using beta feedback. Prototype the leading workflow and record a ship, revise or defer decision. Measure time to add and organize a 50-link batch and successful handoffs by browser.
- [ ] **UDM-25** Prototype one pinned model snapshot and selective repair against a trusted piece manifest. Verify missing pieces and changed revisions independently.
- [ ] **UDM-26** Prototype permitted media on owned fixtures. Compare playlist selection and clip export against the [specialist references](research/market.md). Record input bytes and output size separately. Validate muxed duration, audio sync, temporary space, licensing and signed helper updates. Decide whether to ship.
- [ ] **UDM-27** Build Windows and Linux client prototypes in that order. Demonstrate the same CLI recovery fixtures, native secure storage, file safety and app packaging before choosing stable UI frameworks.

## Working agreement

Each change should state its task ID, user-visible behavior, tests run, known limitations and migration impact. For networking changes, include a failing fixture and a passing regression. Revisit estimates after M1 and M3 with actual build and browser data. Keep proposed features separate from shipped features.
