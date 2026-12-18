# Architecture and correctness rules

> **0.1.0 implementation** — See the [beta report](beta.md) for shipped features, test results and deviations. This document includes future work.

## Proposed layout

| Path | Owner and boundary |
|---|---|
| crates/udm-core | Rust job model, interval math, policies, typed errors and state transitions. No Apple APIs. |
| crates/udm-engine | Tokio runtime, reqwest with rustls, scheduler, storage and rusqlite. One engine instance owns each profile. |
| crates/udm-cli | Headless test driver. Exclusive profile while running. A future user CLI should send commands to the active app. |
| crates/udm-ffi | UniFFI records and opaque handles. No borrowed buffers, filesystem handles or file content cross into Swift. |
| apps/macos | Swift 6, SwiftUI, AppKit, Keychain, file authorization, network policy, menu bar and notifications. |
| extensions | TypeScript message schema, shared UI, Safari adapter and Chromium native host. |
| tests/fixtures | Loopback HTTP server, reproducible bytes, expected digests, request log, fault controls and benchmark runner. |

These paths describe planned code. Add each directory when the first working component lands. Keep a single Cargo workspace and lockfile. Pin the Rust toolchain and match the UniFFI runtime and generator versions.

## Process model

Swift starts the embedded engine once per app session. Keep I/O off the main actor. Submit short commands through an isolated Swift wrapper. Poll snapshots initially at up to four updates a second while visible. Use revision numbers to reject stale views. Closing a window detaches the view. Quitting stops admissions, drains writers and checkpoints every active job. A forced kill uses the last durable checkpoint.

The browser host validates a versioned message and passes it through authenticated local IPC to the app. It cannot open the database independently. Safari uses its extension handler and an app handoff appropriate to the signed build. Test the app-closed case early. If the app cannot accept a handoff, return a clear failure and leave the browser option available.

### First interface

| Command | Required semantics |
|---|---|
| enqueue(request_id, source_ref, destination_ref, options) | Persist once. Repeating the same request returns the same job ID. Reject a different payload using an existing request ID. |
| snapshot(since_revision) | Return changes and deleted IDs, or a full snapshot after restart or a revision gap. Never include credentials. |
| pause(job_id), resume(job_id), cancel(job_id) | Serialize per job. Acknowledge requested versus completed state separately. Preserve partial data unless discard is confirmed. |
| replace_source(job_id, source_ref) | Revalidate identity. A changed resource needs approval and a new partial generation. |
| set_policy(policy), shutdown() | Update global limits without restarting jobs. Shutdown waits for the final checkpoint or returns a specific failure. |

### Job lifecycle

Queued → Inspecting → Transferring → Verifying → Finalizing → Completed.

- Manual pause goes through Pausing to Paused. A retry deadline or network policy goes to Waiting. Only eligible work may resume automatically.
- Ambiguous identity, disk errors, expired authorization and checksum failures go to Needs Attention. An explicit user action determines the next state.
- Cancel drains work, marks Cancelled and keeps the partial until discarded. A completed file must survive a history deletion.
- Assign a generation to each replacement and tag worker events with it. Ignore stale events. Drain old writes and use a distinct partial path before starting another generation.

## Transfer algorithm

1. Allow HTTP(S) GET in beta. Treat names from URLs and Content-Disposition as suggestions. Remove path components and reserved names. Allocate an exclusive partial on the destination volume. Refuse unintended symlink traversal or overwrite.
2. Prefer a single GET for one-use links. For eligible reusable URLs request a small initial range with identity encoding and retain valid bytes. Avoid mandatory HEAD. A 200 at the start becomes a single stream. Validate each 206 before writing. Accept unknown length only as a well-framed single stream and show indeterminate progress.
3. For parallel or resumed transfer require the same resource, same strong ETag, fixed total and compatible encoding. Persist half-open intervals [start,end). HTTP end offsets are inclusive, so request end minus one. Reject overlaps, mismatched bounds, truncated bodies or totals beyond supported integer limits. See [engineering sources](research/engineering.md).
4. Schedule disjoint bounded ranges. Start with one worker and trial two, then four, on suitable large files. Split only unassigned work. Record total goodput, latency and errors. Reduce concurrency when throughput stalls or hosts throttle. Tune thresholds against controlled tests. Do not enable HTTP/3 by default.
5. Share a global token bucket across jobs, then apply file caps and fair scheduling. Limit per-origin workers and outstanding buffers. Measure app payload bytes, including retries. OS buffering can cause short bursts.
6. For 429 and 503 honor Retry-After, otherwise use bounded exponential backoff with jitter for transient failures. Cap retries and expose the next attempt. Stop on authorization errors. Reject unexpected HTML for a binary job. On resume, never append a 200 response. Recheck identity on 416. Offer a clean restart when uncertain.
7. Require complete coverage or clean single-stream completion. Stream SHA-256 over the finished file in byte order. Compare any expected value before publication. Apply platform safety metadata, then finalize on the same volume without clobbering existing files.

## Persistence and recovery

Keep SQLite in local app data with a single serialized writer, migrations, foreign keys and explicit durable commits. Store byte indices as checked signed 64-bit integers. Use the following records.

| Record | Minimum fields |
|---|---|
| jobs | ID, generation, request ID, state, queue, display name, source reference, destination reference, partial ID, size, validator, encoding, expected and computed hashes, retry deadline, error code, revision |
| ranges | Job, generation, start, exclusive end, local block digest where available. Coalesce only where validation data remains usable. |
| queues and policies | Priority, concurrency, time window, time zone, caps, network rules and user pause flag |
| events | Bounded, redacted state changes and reason codes. No raw request headers, URL queries or local paths. |

Write bytes → finish pending writes → sync partial → commit completed intervals. Never infer progress from file length. Treat uncommitted bytes as missing. Verify local block digests before trusting an externally changed partial or conservatively restart. If a volume disappears, wait for the same volume or explicit relocation.

Before renaming, persist a Finalizing record with intended destination, file identity and hash. On restart reconcile the partial and final path. Only mark complete when the intended file is present and matches. Preserve unrelated files and ask for help if identity is ambiguous. Test both sides of every commit boundary.

## Privacy and platform constraints

- Resolve signed URLs and credentials through protected storage using opaque references. If protection is unavailable, use memory-only access and ask for the URL again after relaunch. Make original-page retention optional.
- Allowlist browser extension IDs. Validate schema, size, URL scheme and user intent. A page cannot supply a filesystem path, executable action or arbitrary request headers. Confirm local-network targets. Revalidate redirects, block HTTPS downgrades and strip cross-origin authorization.
- Keep TLS verification on. Preserve macOS quarantine and never auto-run files. Keep permission grants scoped to selected locations. Make diagnostics local, redacted and explicitly exportable.
- Start with HTTP/1.1 and HTTP/2. Test platform trust stores, proxies, file handles, volume identities and filename constraints independently on each OS.
