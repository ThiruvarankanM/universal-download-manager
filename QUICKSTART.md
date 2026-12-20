# Universal Download Manager 0.6.0

Apple Silicon Mac • macOS 14 or newer • Public beta

If this Mac already has Universal Download Manager in your Applications folder, open that copy. For a fresh install, drag the application from the disk image into Applications. This beta build is locally signed. It has no Apple Developer ID signature or notarization. macOS may block downloaded copies.

## One window for files and media (Mac build 9 and later)

Press Command-N or click +. **Auto** recognizes a single YouTube page, common audio and video files, and HLS or DASH manifests. Choose **File** to queue a direct URL unchanged or **Media** to select a format for another supported site. Shift-Command-M opens the same window in Media mode. Direct file batches use the queue. Export media pages one at a time.

Opening the window checks the clipboard once for HTTP or HTTPS links. Turn this off in Transfer settings under Privacy. A browser handoff or drop uses the supplied links. Nothing downloads until you confirm.

## Download a file

1. Press Command-N and paste a direct HTTP or HTTPS file link. To add a batch, paste up to 100 different links, one per line.
2. Check the proposed filenames and destination. Use a local APFS folder. Existing files are kept. If you have a trusted SHA-256 for one file, expand Advanced and paste it before starting.
3. Select Download. Click a row to see the location, resume status and checksum. Use the folder icon to show a finished file in Finder.

UDM skips repeated URLs in a batch, including links that differ only by fragment. Different query strings are preserved. Select Sort into folders by file type to preview category folders under your destination. Folders are created when you submit. Category folders cannot be symbolic links.

For one direct URL, Check size sends an optional HEAD request to the original host. It does not follow redirects or forward browser cookies. Skip this for one-use links. Resume estimates depend on server headers and are confirmed during transfer. A server-suggested filename requires a separate click.

For public GitHub projects, paste a repository URL or a release page and choose Find release files. Select one asset. UDM fills in a published SHA-256 when available. Public API limits apply.

## Models and media

- Choose Model downloads, enter a public Hugging Face ID such as google-bert/bert-base-uncased and select Find files. Filter and select up to 100 files. UDM pins the displayed revision and uses published LFS digests where available. Allow extra room for unknown sizes.
- Shift-Command-M opens Media export. Use a current yt-dlp, Deno and FFmpeg. If YouTube refuses a stream with HTTP 403, check for a yt-dlp update and retry with a public video. Only export content you have permission to save. Media runs outside the transfer queue and its speed limits. Avoid sensitive URLs because external tools can expose them.

### Choosing an export format (Mac build 8 and later)

Open Media export with Shift-Command-M. Choose **Format** and, for video, **Quality**. MP4 is the default and uses H.264 and AAC for QuickTime. WebM and MKV are also available. MP3 and M4A export audio only. A resolution sets an upper limit. Best video uses the highest ranked available source. Conversion can take extra time, temporary disk space and some image quality when the codecs change.

Finished files go directly into the selected folder. UDM keeps readable titles and adds a number if the name is taken. Show in Finder selects the saved files. Keep UDM open through conversion. To run the local media tests with the media tools installed, use the following commands from the repository root.

```sh
mkdir -p .build
swiftc -parse-as-library apps/macos/Media*.swift tests/MediaTest.swift -o .build/media-test
python3 tests/media.py
```

## Control transfers

- Command-comma opens transfer settings. Choose your overall speed cap, simultaneous files and maximum requests per file. A file can also have its own cap in Details.
- Set matching start and stop hours for all-day downloading. A start later than the stop runs overnight. The Mac must be awake and UDM running. The queue hold button pauses all scheduling until you continue.
- Close the window to keep downloading. Reopen from the menu bar. Command-Q stops work and saves resumable progress.
- A direct link with stable byte ranges and a strong server identifier can resume. Other files may start from zero. For one-use links set requests per file to one before adding the link.
- A changed source or a checksum mismatch requires attention. Use New link to start a separate copy. When the expected SHA-256 is trusted and the new link supports ranges, UDM can reuse intact blocks and check the assembled file. The original partial stays until you discard it. Removing a completed entry leaves its saved file intact.
- Downloaded means the transfer finished. Verified means a supplied digest matched. Neither is a malware scan.

## Keyboard controls

Use the Transfers menu to operate on the selected row. Option-Command-P pauses, Option-Command-R resumes, Command-R reveals a completed file and Option-Command-K checks it. Shift-Command-P holds or continues the entire queue. Option-Command-I toggles Details.

## Check and repair files

Select a completed file, open Details and choose Check file now. A match means the file is unchanged since download. If the download had an expected SHA-256, choose Repair to a new copy to restore damaged or missing bytes. Keep the original history entry. A fresh range probe is required and incompatible servers or older history may require downloading the entire file again.

If UDM reports a changed destination, reconnect the original disk and restore the original folder. For new Mac jobs, UDM checks the volume UUID and directory identity before writing. Use a local APFS volume. Jobs created before 0.4.0 lack the volume UUID. Check their destination before resuming. Choose a new destination if the folder identity has changed permanently.

## Updates

Choose Check for Updates from the app menu. Optional startup checks contact GitHub at most once per day after a successful check. Updates include beta versions. The app checks an Ed25519 signature on the version and SHA-256 and offers to save the verified disk image. Installation is manual. These project signatures are separate from Apple signing and notarization.

## Browser options

Drag public download links into UDM or use Shift-Command-V to open the clipboard for review. For optional browser tools, copy the Browser folder off the disk image before ejecting it.

- Safari — A development web extension is embedded. This ad hoc build may be unavailable in Safari settings. The fallback is to open Safari.html and drag its bookmarklet to Favorites.
- Chrome or Chromium — In the extensions manager enable Developer mode and load the unpacked chromium folder. Right-click a link and choose Send link to UDM. Use the toolbar to search by filename or host and filter by type. Select visible files or individual rows, then Review in UDM. HLS and DASH playlists use Media. The list shows up to 500 candidates. A batch holds up to 100 URLs or 24 KiB of URL text. Copy links is available if the native connector is unavailable.
- Firefox — For temporary testing, load firefox/manifest.json from about:debugging. Restarting Firefox removes the temporary extension.
- For direct handoff, open UDM settings, then select Enable under Browser connector. Select Remove before moving or deleting UDM. A handoff opens review and requires your confirmation.

The Mac app receives public links through a custom URL scheme. The app asks you to review them first. Paste signed or private links directly into UDM. Websites that require browser cookies, POST requests, streaming players or DRM should stay in the browser.

Optional tab capture handles ordinary clicks on links marked for download and on recognized archives, installers and model files. It starts off, ends on navigation and skips modified clicks. It cannot take over every browser download. Update both the extension and app to 0.6.0 for batches. Reload the unpacked extension after replacing its files.

## Local data

macOS stores the queue in ~/Library/Application Support/Universal Download Manager. This folder contains the SQLite database and a local key for encrypted source links. Anyone with access to both can recover links. Protect the whole folder. Settings offers an optional move to Keychain. Keep the file key if you need to roll back to 0.1.0. Back up the profile with UDM closed before upgrading. Download names, hosts, paths and hashes are visible in the database. Incomplete files live in the destination folder as hidden .udm-*.part files.

## Signed-in downloads

Select one link from the current page that shares the page's scheme, host and port. Choose **Save in browser** to use that site's signed-in session. Check the browser's download list for progress and any prompts. This action uses a regular browser download, so UDM queue controls and checksum verification do not apply. It does not read your cookies or send the link to the desktop app. Form submissions, DRM and stream manifests are excluded.

## Windows and Linux

Install the Windows Setup or Debian package. Open UDM and choose **Connect browser** after the queue loads. Load the Chromium or temporary Firefox extension as above. Keep the desktop open and reconnect each session. For one file, approve the host and use Save link as. For multiple files, choose a folder and review the names before selecting Download. The portable archives support Copy links followed by Review clipboard.
