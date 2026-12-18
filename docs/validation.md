# Validation and release checks

All thresholds below are proposed engineering targets. No benchmark has been run. Store results with the build revision and environment. Do not commit private URLs, credentials or download payloads.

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

Use a local server for deterministic faults and a separate controlled network for throughput. Compare the UDM single-stream control, adaptive UDM, Safari and Haul on the same Mac. Run IDM on Windows against the same endpoint. Record OS and hardware differences. A cross-OS result cannot isolate the engine.

Run five randomized repetitions per supported condition using 100 MiB and 2 GiB files. Include high latency, loss, a slow worker and server throttling. Control caches, power state and other traffic. Report median, range and failed runs. Record completion time and independent verification time separately for every product. Identify protocols and request counts from server logs. Do not discard failed trials.

| Revision and platform | Fixture and mode | Attempts / failures | Median seconds | Extra bytes | Peak RAM | CPU and energy | SHA-256 outcome |
|---|---|---|---|---|---|---|---|
| Pending | Pending | — | — | — | — | — | — |

## Release checklist

- [ ] Automated core tests pass on macOS, Windows and Linux. UI and browser combinations tested on claimed versions.
- [ ] No unresolved corruption, unintended overwrite, lost accepted job, security exposure or repeated crash in required scenarios.
- [ ] Review dependencies and licenses. Scan the release package for unexpected components. Confirm privacy defaults and redacted user-facing logs.
- [ ] Test signing, notarization, offline launch, supported browser installation and quarantine on a clean Mac.
- [ ] Exercise upgrade and rollback using a copy of an older profile. Document known limitations, recovery steps and supported OS versions.
- [ ] Record the build identifier, package hash, sign-off and release decision. Publish only claims backed by results.
