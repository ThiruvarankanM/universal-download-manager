# Product and release scope

> **0.1.0 implementation** — See the [beta report](beta.md) for shipped features, test results and deviations. This document includes future work.

## Who should choose UDM?

A Mac user downloading 5–100 GB installers, creative assets, datasets or models should be able to keep working, change networks, and understand what happened after an interruption. The three outcomes to measure are bytes saved after recovery, how closely combined traffic follows a chosen budget, and how often a user can resolve a failure without starting over.

[The competitor review](research/market.md) shows that a native Mac interface, browser capture and checksums are established features. UDM’s proposed advantage is easy-to-understand recovery, predictable bandwidth sharing and verified results in a single workflow. No speed advantage has been established.

## How we will decide what to add

Keep the first beta focused on the three stories below. During opt-in trials, ask what people use now, observe them recover the same interrupted file in both products and ask which one they would keep. Record the reason and any uncertainty about saved data. A task failure involving data loss takes priority over feature requests.

| Candidate after beta | Evidence needed before committing |
|---|---|
| Notch controls, floating progress, Raycast or a command palette | Compare a prototype to menu-bar controls and Shortcuts. Keep one that reduces task time without hiding controls on external displays or Macs without a notch. |
| Drive, Dropbox or OneDrive batch import | Identify repeated folder-import demand. Start with read-only public links. Demonstrate pagination, safe names and recovery when one item fails before requesting account access. |
| Video clips, playlists, subtitles and audio export | Show recurring demand and validate on owned media. Measure transferred bytes separately from output size. An exported short clip may still require downloading the entire source. |
| Automated connection tuning and health diagnostics | Use the engine benchmark to decide when more requests help. Show a specific cause and remedy for throttling, a lost drive or a stale link. |

Treat these as experiments. Record the relevant baseline, user benefit, maintenance cost and a ship, revise or defer decision for each.

## First beta

| Surface | Required behavior |
|---|---|
| Add downloads | Paste, drop or import text links. Preview source host, filename, size when known, destination and queue. Optionally enter expected SHA-256. Show duplicates and collisions individually. Do not fetch single-use links for preview without user intent. |
| Library | Sidebar for active, queued, paused, needs attention and completed. Search by filename or source host. Keyboard-accessible table with progress, speed, ETA when reliable, size and status. Bulk pause and resume. |
| Inspector | Show saved bytes separately from received bytes, source host, resume capability, retry time and verification outcome. Optional details reveal ranges and negotiated protocol. Redact sensitive query parameters. |
| Recovery | One primary action per cause, such as reconnect drive, choose folder, replace link or retry later. Preserve the existing partial through replacement. |
| Queue and schedule | Reorder jobs, set concurrency and an aggregate cap, optionally lower individual limits. A local-time overnight window resumes eligible jobs when awake. Never override manual pause. |
| Mac integration | Menu bar summary, Dock progress, notifications, Finder reveal, keyboard navigation, VoiceOver labels, light and dark appearance. Explicit Quit checkpoints. Closing the window keeps the app running. |
| Browser | Explicit Send to UDM in Safari and Chrome. Preview a link before accepting it. Keep ordinary browser download available. Test Edge, Brave and Firefox before adding support labels. |

## Three acceptance stories

**A link expires with 19 GB saved.** The user sees how much data remains, the source host and a Replace Link action. A matching strong validator on the same resource permits resume. A different resource starts separately after confirmation. Explain the additional disk cost. Never erase the old partial during validation. Give users a cleanup option after success.

**Five jobs run during a call.** Set one 5 MB/s cap for the app. The combined queue respects it. A temporary quiet period can expire automatically. Users can prioritize one job without starving others. On a constrained network present a reason for holding large jobs and a one-time override.

**A batch contains an existing file, an unknown length and a checksum.** Show known bytes plus the number of unknown sizes. Default to keeping both files on name collision. Require explicit confirmation to replace. Report checksum mismatch separately from a network failure. Removing a history entry must never delete a completed file.

## Status language

| User sees | Meaning |
|---|---|
| Waiting for network | Policy or connectivity prevents transfer. Allow an override only for policy holds. |
| Pausing | Outstanding writes are draining. Display Paused after the checkpoint commits. |
| Needs attention | Retrying without intervention could waste data or damage an existing file. |
| Downloaded | The transfer completed and passed framing and coverage checks. No trusted expected digest was supplied. |
| Verified | The calculated SHA-256 matches an expected digest. Show its origin. This makes no malware-safety claim. |
| Checksum mismatch | Keep the result out of the final destination name. Offer retry or discard. |

## Subsequent releases

1. **Power users** — Saved rules by domain, file type and size with a preview, queue-specific limits, Shortcuts, CLI, Firefox, opt-in site capture, current-page link collection and public GitHub Releases. GitHub can ship earlier only after the core beta checks pass.
2. **Large collections** — Hugging Face revision selection, external-drive preflight, missing-file retry, trusted mirrors and selective repair when piece hashes exist.
3. **Media** — Start with authorized direct media, then evaluate unprotected HLS/DASH, track selection, subtitles and muxing. Validate formats, licensing, disk needs and helper updates. No DRM bypass. Treat FFmpeg and yt-dlp as candidates.
4. **Platforms** — Run engine tests on all three operating systems from the start. After Mac stability, build Windows and then Linux clients using the same job contract. Choose each UI toolkit after a packaging prototype.

Defer torrent support, remote control, cloud sync, site crawling, automatic extraction, FTP/SFTP, paid tiers and background transfers after explicit quit until demand and costs are measured. The beta uses no account and sends no analytics by default.
