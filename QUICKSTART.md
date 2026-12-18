# Universal Download Manager 0.1.0

Apple Silicon Mac • macOS 14 or newer • Private beta

If this Mac already has Universal Download Manager in your Applications folder, open that copy. For a fresh install, drag the application from the disk image into Applications. This private build is locally signed. It has no Apple Developer ID signature or notarization. macOS may block downloaded copies.

## Download a file

1. Press Command-N and paste a direct HTTP or HTTPS file link. To add a batch, paste up to 100 different links, one per line.
2. Check the proposed filenames and destination. Use a local APFS folder. Existing files are kept. If you have a trusted SHA-256 for one file, paste it before starting.
3. Select Download. Click a row to see the location, resume status and checksum. Use the folder icon to show a finished file in Finder.

For public GitHub projects, paste a repository URL or a release page and choose Find release files. Select one asset. UDM fills in a published SHA-256 when available. Public API limits apply.

## Control transfers

- Command-comma opens transfer settings. Choose your overall speed cap, simultaneous files and maximum requests per file. A file can also have its own cap in Details.
- Set matching start and stop hours for all-day downloading. A start later than the stop runs overnight. The Mac must be awake and UDM running. The queue hold button pauses all scheduling until you continue.
- Close the window to keep downloading. Reopen from the menu bar. Command-Q stops work and saves resumable progress.
- A direct link with stable byte ranges and a strong server identifier can resume. Other files may start from zero. For one-use links set requests per file to one before adding the link.
- A changed source or a checksum mismatch requires attention. Use New link to start a separate copy. The original partial stays until you discard it. Removing a completed entry leaves its saved file intact.
- Downloaded means the transfer finished. Verified means a supplied digest matched. Neither is a malware scan.

## Browser options

Drag public download links into UDM or use Shift-Command-V to open the clipboard for review. For optional browser tools, copy the Browser folder off the disk image before ejecting it.

- Safari — Open Safari.html and drag the button to Favorites. It is a bookmarklet.
- Chrome or Chromium — In the extensions manager enable Developer mode and load the unpacked chromium folder. Right-click a link and choose Send link to UDM, then Open UDM.

These shortcuts send public links through a custom URL scheme. The app asks you to review them first. Paste signed or private links directly into UDM. Websites that require browser cookies, POST requests, streaming players or DRM should stay in the browser.

## Local data

macOS stores the queue in ~/Library/Application Support/Universal Download Manager. This folder contains the SQLite database and a local key for encrypted source links. Anyone with access to both can recover links. Protect the whole folder. Download names, hosts, paths and hashes are visible in the database. Incomplete files live in the destination folder as hidden .udm-*.part files.
