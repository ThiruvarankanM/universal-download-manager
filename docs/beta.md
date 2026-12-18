# Universal Download Manager 0.1.0

Private Apple Silicon beta · 19 December 2026

The Mac app and Rust helper ship together. No separate Rust runtime or server account is needed. The download includes optional Chromium and Safari shortcuts. See QUICKSTART.md for controls and limitations.

## Verified locally

- Rust formatting, two unit tests, strict Clippy, optimized build and ad hoc signature verification.
- A temporary Swift app opened the library, processed a test handoff, transferred 64 KiB through the helper and quit cleanly. The test checked the resulting bytes. The installed release app and its helper launched on macOS 27.3.
- The loopback integration suite tested ranged, whole, empty, unknown-length and weak-validator responses. It rejected malformed ranges, denied access, unexpected HTML and SHA-256 mismatches.
- After a forced stop at 80 MiB, the server saw 20 remaining one MiB requests for the 100 MiB fixture. The result matched an independent SHA-256. The same-size changed object was held back.
- Queue hold, duplicate rejection, URL redaction, pause across a restart, partial discard and Retry-After passed.
- Across five simultaneous loopback transfers, a 5,000,000 B/s combined limit yielded 4,983,842 payload B/s over 60.11 seconds after warm-up. Every job advanced by more than 59 MB. This measures application payload on one machine.
- The disk image verified and its mounted app compared equal to the installed bundle.

## Scope and limits

The app uses a SwiftUI front end built with the Swift compiler in Swift 5 language mode and a Rust process communicating over standard streams. The proposed UniFFI integration was replaced by this process boundary. Source URLs are encrypted using a local file key. The profile includes both the key and database. There is no Keychain integration yet.

The Chromium extension and Safari bookmarklet use explicit URL review. Native browser capture, authenticated sessions, media extraction, Windows and Linux clients, and automatic updates are outside this build. Browser shortcuts and external drives have not been tested end to end. Use an APFS folder with hard links and extended attributes. Changed or nonresumable sources may need a fresh download. The request ramp is experimental. There is no comparative speed claim.

This build is ad hoc signed. Developer ID signing, notarization, clean-machine compatibility, and the wider release checklist remain open.
