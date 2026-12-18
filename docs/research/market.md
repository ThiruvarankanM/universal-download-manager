# IDM for Windows and a Mac product plan

19 December 2026 • Product research • See the [roadmap](../roadmap.md) for release scope

Build for people downloading large files while they work on a Mac. Test three promises. The queue shares a single bandwidth budget. The app can explain which bytes it saved and which it must fetch again. When trustworthy verification data is available, it checks the result before declaring success.

## What exists in IDM

The newest entry on [Tonec’s release page](https://www.internetdownloadmanager.com/news.html) is 6.43 Build 20, released December 3, 2026. That matches the installer inspected in our [REA study](idm-evidence.json). The study found byte range formats, If-Range, browser host registrations and queue-related strings. It did not measure runtime behavior. The inventory below describes published capabilities. Some manual pages still reference legacy browsers.

| Area | Windows behavior | Mac decision |
|---|---|---|
| [Browser integration](https://www.internetdownloadmanager.com/support/options.html) | Browser extensions, automatic takeover by file type, excluded sites and URLs, modifiers to force or bypass capture, clipboard monitoring | Start with explicit handoff and per-site preferences. Keep ordinary browser downloads available. |
| [Adding files](https://www.internetdownloadmanager.com/support/starting.html) | Start now, download later, ZIP contents preview, browser context menu, drag and drop, clipboard and Add URL | Offer a compact sheet with filename, location, available space, queue and whether resume is known. |
| [Bulk import](https://www.internetdownloadmanager.com/support/import_downloads.html) and [page links](https://www.internetdownloadmanager.com/features2.html) | Extract links from text, edit the list before import, add batches from clipboard or collect linked files on a page | One review screen with filters, duplicate detection, predicted destinations and known total size. Mark unknown sizes. |
| [Transfers](https://www.internetdownloadmanager.com/features2.html) | Dynamically divide remaining work, reuse available connections and recover after interruption. The vendor describes splitting the largest remaining segment in half. | Compare single-stream and adaptive ranges. Avoid mandatory high concurrency on small files and rate-limited sites. |
| [Main window](https://www.internetdownloadmanager.com/support/main.html) | Start, resume, stop, stop all, remove entries, clear completed items, view speed, progress and ETA, edit properties and descriptions | Separate removing history from deleting files. Add a searchable Needs Attention view. |
| [Expired links](https://www.internetdownloadmanager.com/register/new_faq/sites2_3.html) | Refresh Download Address can return the user to the source page to obtain a replacement link | Save the source with permission. Show what will be reused before committing to a replacement. |
| [Bandwidth](https://www.internetdownloadmanager.com/register/new_faq/functions11.html) and [connection options](https://www.internetdownloadmanager.com/support/options.html) | Speed limit per download, per-server connection exceptions and data quotas over time | Global budget first, optional per-queue and file limits below it. A data quota and a speed limit solve different problems. |
| [Queues](https://www.internetdownloadmanager.com/support/idm-scheduler/idm_scheduler.html) | Multiple named queues, drag to reorder, move files between queues, set simultaneous files, retry failed jobs and schedule starts and stops | Initial queues for Now, Overnight and Waiting for network. Allow custom queues. |
| [Synchronization](https://www.internetdownloadmanager.com/support/idm-scheduler/idm_scheduler.html) | Recheck remote files for changes at intervals. Completion actions can run a program, disconnect or shut down. | Offer opt-in release watchers and Shortcuts. Avoid automatic execution of downloaded files. |
| [Media](https://www.internetdownloadmanager.com/news.html) | Browser video panel, handling separate audio and video, TS resume fixes, TS-to-MP4 conversion and MKV muxing. Builds 19 and 20 reduce intermediate assembly for large files. | Start with permitted direct media. Prototype unprotected adaptive streams separately. Show track and resolution choices only when available. |
| [Grabber](https://www.internetdownloadmanager.com/support/idm-grabber/starting.html) | Templates for downloading site content such as images, audio or an offline site, with filtering and scheduling | Ship current-page collection first. Defer recursive crawling and offline rewriting. |
| [Organization](https://www.internetdownloadmanager.com/support/main.html) | Categories by file type, automatic save folders and selectable destinations | Combine source domain, extension, size and project in previewable rules. |
| [Connectivity](https://www.internetdownloadmanager.com/support/options.html) and [authentication](https://www.internetdownloadmanager.com/features2.html) | HTTP(S) and FTP workflows, proxy and SOCKS preferences, site credentials, Basic, Negotiate, NTLM and Kerberos, legacy dial-up and VPN controls | Prioritize HTTP(S), system proxies and scoped Keychain storage. Test each enterprise authentication method before promising compatibility. |
| [Automation](https://www.internetdownloadmanager.com/support/comand_line.html) | Command-line download parameters, queue actions and silent workflows | Provide Shortcuts actions and later a local CLI returning a job ID. |
| [Desktop features](https://www.internetdownloadmanager.com/features2.html) | External scanner integration, dark theme, configurable columns and toolbars, languages, update checks and drag-out of completed files | Preserve macOS quarantine, Finder reveal, Quick Look for completed files, menu-bar progress, Dock status, accessible controls and notifications. |

IDM’s [protected media FAQ](https://www.internetdownloadmanager.com/register/new_faq/video7.html) excludes copy-protected streams. A web player or a signed URL does not imply a reusable direct download. Keep browser-only transfers in the browser when needed.

## Competitive findings

| Reference | Already offered | Decision |
|---|---|---|
| [Haul](https://haul.sibiraj.dev/) | Free Mac app with browser extensions, fresh links, schedules, SHA-256, archive extraction, menu bar, Dock, sharing and CLI | Closest day-one comparison. Native styling and checksums alone are weak reasons to switch. |
| [Progressive Downloader](https://macpsd.net/) | Multi-threaded transfers and mirror search | Prefer publisher-supplied mirrors with reliable identity information. |
| [Free Download Manager](https://www.freedownloadmanager.org/features.htm) | Traffic control, Android initiation, media preview and conversion, add-ons and torrents | Test demand for sending a job from a phone. Defer torrents and a full converter. |
| [JDownloader Packagizer](https://support.jdownloader.org/en/knowledgebase/article/what-is-the-packagizer) | Rules for new links with a rule test function | Preview the outcome on an actual incoming batch and allow one-time exceptions. |
| [aria2](https://aria2.github.io/manual/en/html/aria2c.html) | Multiple sources, Metalink and piece-level integrity checks | Use as a benchmark. Design selective repair for trusted piece hashes. |

## Three workflows worth demonstrating

### 1. A 20 GB transfer expires at 95%

Show the retained 19 GB, source, last successful checkpoint and proposed next action. Request a fresh link through the original browser or a supported provider. For the same resource, use a strong validator, If-Range and validated Content-Range responses under [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110.html#section-13.1.5). Never append an unexpected full response. Recheck metadata after a 416. Never accept a login page as the requested installer.

For a different URL, equal size and filename cannot prove identity. In beta, restart in a separate partial file when resource identity changes. Investigate cross-resource reuse only with trusted provider metadata and digest verification in a later release. Preserve the original partial until verification succeeds or the user chooses otherwise. A whole-file digest can establish a match after completion. Only suitable piece hashes can identify damaged blocks for selective repair. Display separate statuses for downloaded, checksum calculated, verified against a trusted digest, and mismatch. A checksum does not establish that software is safe.

### 2. Five downloads during a meeting

A single 5 MB/s cap applies across the queue. Give the urgent item up to 4 MB/s while other jobs share the remaining capacity, redistributing unused bandwidth. Offer a one-click quiet period that expires automatically. Let users hold large jobs on expensive connections or Low Data Mode, with a visible override. Apple documents [expensive networks](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/allowsexpensivenetworkaccess) and [constrained networks](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/allowsconstrainednetworkaccess). Treat system flags as signals, not a guarantee of the user’s data plan.

Use the [shared Rust engine](../architecture.md) for transfers. Measure negotiated protocol, throughput, retries and error responses. Reduce parallelism when it stops improving throughput. Validate HTTP/3 and system proxy behavior separately before promising support.

### 3. Download a software release or model repository

For [GitHub Releases](https://docs.github.com/en/rest/releases/assets), show candidate Mac assets, architecture hints, version, size and the expected digest where provided. Let users confirm ambiguous names. Store the release asset identity and check the completed file. Offer notification of a newer release without running it automatically.

For [Hugging Face](https://huggingface.co/docs/huggingface_hub/en/guides/download), pin a revision, preview selected files and required storage, preserve directory structure, and retry missing files as a group. Begin with public repositories. Keep restricted access with the provider. Validate external-drive availability before starting.

## What REA established

The [selected static evidence](idm-evidence.json) records the hash of IDMan.exe from the official trial, REA evidence IDs, file offsets and imported libraries. REA 7.2.0 inspected PE imports and printable strings without running the program. MFC class names and symbols strongly suggest native Windows C++. Winsock and WinINet are delay imports. SQLite names and distributed OpenSSL libraries do not establish the storage schema or the TLS path used for any given transfer. The segmentation policy above comes from published documentation. No Windows performance results are available.

Keep REA in research. Implement UDM independently from public standards, observed behavior and our own tests. Do not ship other products’ binaries or assets.
