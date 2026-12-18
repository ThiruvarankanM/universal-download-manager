# Validation and release checks

> **0.1.0 implementation** — See the [beta report](beta.md) for shipped features, test results and deviations. This document includes future work.

All thresholds below are proposed engineering targets. The local beta measurements are recorded separately. Store results with the build revision and environment. Do not commit private URLs, credentials or download payloads.

## First reproducible demonstration

1. Serve 104,857,600 deterministic bytes on loopback with a fixed ETag and an independently computed SHA-256. Record each requested interval and response status. Set a one MiB checkpoint interval in this test.
2. Start a fresh CLI job. Stop its process without graceful shutdown immediately after the durable counter reaches 83,886,080 bytes. Preserve its profile and destination.
3. Restart against the same bytes. Require conditional requests covering only the outstanding 20 MiB of payload. Separately record metadata requests. Verify the output using an independent checksum utility.
4. Repeat with different bytes of identical length and a different strong ETag. Have the server return a full 200 on failed If-Range. Expect Needs Attention and a preserved partial. Approve restart and verify only the new hash.
5. Repeat with an ignored Range, truncated body and invalid bounds. Record outcomes and retain one automated test per failure.

## Required test matrix

| ID | Scenario | Acceptance criterion |
|---|---|---|
| R1 | Stable file, forced kill, then restart | Complete coverage and correct hash. Zero re-fetch of committed payload in the controlled demonstration. |
| R2 | Changed ETag, same size, resumed 200, 416 or changed encoding | No unsafe append. Revalidate or ask to restart. No false success. |
| R3 | Weak or absent ETag, ignored initial range, unknown size, zero bytes | Safe full-stream fallback or explicit restart. No invented ETA. Correct zero-byte file when valid. |
| R4 | Short body, wrong Content-Range, duplicated range, out-of-order replies, offsets over 4 GiB | Reject bad intervals, handle valid reordering, no double-counting and no integer wrap. Use sparse fixtures. |
| R5 | Kill before and after file sync, database commit and rename | Recover to a consistent partial or one verified final file. Never trust a sparse file’s size. |
| R6 | Disk full, unplugged drive, switched volume, revoked access, modified partial or duplicate filename | Actionable pause. Existing user data unchanged. No writing to an unintended disk. |
| R7 | Cancel during delayed write, then replace or restart | Old writes finish against the old generation only. New bytes match the expected digest. |
| R8 | Expired URL, login HTML, mismatched expected hash and 429/503 | Never save an error page as an installer. Respect retry deadlines, bound attempts and surface mismatch. |
| B1 | Five large jobs, combined 5,000,000 B/s cap, fast server | Within 5% of the cap over a steady 60 seconds after warm-up under saturation. Record short bursts and starvation separately. |
| B2 | Single stream versus adaptive, unrestricted server | Proposed maximum 5% median slowdown. If missed, narrow when parallel mode activates and repeat. |
| B3 | Throttled per request and separately throttled per origin | Demonstrate useful speedup on the first and backoff on the second. No request storm or incorrect bytes. |
| U1 | Lost handoff reply, duplicate request, rejected origin, missing host, app closed | At most one durable job per request ID. Clear failure and browser option if not accepted. |
| U2 | Manual pause, overnight schedule, sleep and wake, time-zone change, hotspot | No unexpected start or overridden pause. State and reason visible. |
| U3 | Keyboard-only controls, VoiceOver, dark mode, large batch and window reopen | All essential commands reachable and labeled. Reopened view agrees with engine snapshot. |
| P1 | Signed URL, redirect, unsupported scheme, hostile filename, invalid certificate, diagnostics export | No secret in logs or exported reports. No unauthorized path, credential forwarding or TLS bypass. |
| P2 | Fresh install, upgrade with old jobs, interrupted migration, rollback | Preserve work. Refuse incompatible schemas safely and restore a tested backup when needed. |

## Benchmark protocol

Use a local server for deterministic faults and a separate controlled network for throughput. Compare the UDM single-stream control, adaptive UDM, Safari, Haul and Neat on the same Mac. Run IDM on Windows against the same endpoint. Record OS and hardware differences. A cross-OS result cannot isolate the engine.

Run five randomized repetitions per supported condition using 100 MiB and 2 GiB files. Include high latency, loss, a slow worker and server throttling. Control caches, power state and other traffic. Report median, range and failed runs. Record completion time and independent verification time separately for every product. Identify protocols and request counts from server logs. Do not discard failed trials.

| Revision and platform | Fixture and mode | Attempts / failures | Median seconds | Extra bytes | Peak RAM | CPU and energy | SHA-256 outcome |
|---|---|---|---|---|---|---|---|
| Pending | Pending | — | — | — | — | — | — |

## Competitor comparisons

Use [the reference list](research/market.md#mac-competitors-and-comparison-priorities) to choose a baseline by task. Run UDM’s correctness tests independently. If another tool lacks a feature or cannot run on the available OS, mark the comparison unavailable and state why. Missing observations do not count as wins.

| Test | Setup | Record |
|---|---|---|
| C1 · Resume and replacement | Interrupt at 80% on a stable URL. Separately expire a signed URL, then offer a different file with the same length. Use disposable fixtures. | Server-observed payload bytes after restart, overlapping byte ranges, user actions, time to a correct file, final hash and any false completion. Separate a safe full restart from an unsafe append. |
| C2 · Aggregate cap | Run B1 using each product’s documented limit controls. If only per-file limits exist, report them separately. Add and remove jobs mid-run. | Configured scope, steady total, peak one-second payload, time to rebalance and longest interval any ready job got no data. |
| C3 · Browser handoff | Send the same public fixture in Safari and Chrome with the app open, closed and unavailable. Count each deliberate click once. | Browser and extension versions, permissions, accepted jobs, duplicates, visible errors and whether fallback worked. |
| C4 · Comprehension | Present a matching expected hash, a missing expected hash and a mismatch in random order. Ask what each result means. | Correct judgments per attempt, time to find the cause and whether the participant would open the file. A computed digest alone cannot establish a match. |

**Paired beta exercise for UDM-22** — With consent, compare UDM and each participant’s usual Mac tool on equivalent fixtures. Alternate which tool goes first. Ask the participant to resume an interrupted transfer and explain whether the output matches an expected digest. Avoid coaching. Count completions and requests for help separately. Report the sample size, current tools, failure reasons and stated preference. A small opt-in group cannot establish market share.

**Result record** — Save the test date, fixture revision, app and edition, OS, hardware, browser, relevant settings, attempts, outcomes and sanitized server measurements. Label each row measured, unavailable or pending. Report defaults and tuned configurations separately. Avoid personal identifiers. Link the report from UDM-13 or UDM-22 before checking it off.

## Release checklist

- [ ] Automated core tests pass on macOS, Windows and Linux. UI and browser combinations tested on claimed versions.
- [ ] No unresolved corruption, unintended overwrite, lost accepted job, security exposure or repeated crash in required scenarios.
- [ ] Review dependencies and licenses. Scan the release package for unexpected components. Confirm privacy defaults and redacted user-facing logs.
- [ ] Test signing, notarization, offline launch, supported browser installation and quarantine on a clean Mac.
- [ ] Exercise upgrade and rollback using a copy of an older profile. Document known limitations, recovery steps and supported OS versions.
- [ ] Record the build identifier, package hash, sign-off and release decision. Publish only claims backed by results.
