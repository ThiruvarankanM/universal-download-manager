import Darwin
import SwiftUI

struct MediaRequest {
  var link = ""
  var format: MediaFormat = .mp4
  var quality = "Best video"
  var subtitles = false
  var playlist = false
  var clip = false
  var start = 0
  var end = 30
  static let qualities = ["Best video", "2160p", "1440p", "1080p", "720p", "480p", "360p"]
  static func youtubePage(_ text: String) -> Bool {
    guard let url = URL(string: text), let host = url.host?.lowercased(),
      ["https", "http"].contains(url.scheme), url.user == nil, url.password == nil
    else { return false }
    if host == "youtu.be" { return url.path.count > 1 }
    return (host == "youtube.com" || host.hasSuffix(".youtube.com"))
      && (["/watch", "/playlist"].contains(url.path)
        || ["/shorts/", "/live/", "/embed/"].contains(where: url.path.hasPrefix))
  }
  // Container duration can hide a truncated video track when the audio finished.
  static func mismatchedTracks(_ file: URL) -> Bool {
    guard let info = try? tracks(file) else { return false }
    return mismatch(info)
  }
  static func tracks(_ file: URL) throws -> [[String: Any]] {
    let tool = try Self.find("ffprobe")
    let probe = Process()
    let output = Pipe()
    probe.executableURL = URL(fileURLWithPath: tool)
    probe.arguments = [
      "-v", "error", "-protocol_whitelist", "file", "-show_entries",
      "stream=codec_type,codec_name,pix_fmt,height,duration:stream_tags=duration", "-of", "json",
      file.path,
    ]
    probe.standardOutput = output
    probe.standardError = FileHandle.nullDevice
    try probe.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    probe.waitUntilExit()
    guard probe.terminationStatus == 0,
      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let tracks = root["streams"] as? [[String: Any]]
    else { throw ExportError("FFprobe could not read this file.") }
    return tracks
  }
  static func mismatch(_ tracks: [[String: Any]]) -> Bool {
    var times = [String: Double]()
    for track in tracks {
      guard let type = track["codec_type"] as? String else { continue }
      var seconds = Double(track["duration"] as? String ?? "")
      if seconds == nil, let tags = track["tags"] as? [String: String], let value = tags["DURATION"]
      {
        let parts = value.split(separator: ":").compactMap { Double($0) }
        if parts.count == 3 { seconds = parts[0] * 3600 + parts[1] * 60 + parts[2] }
      }
      if let seconds, seconds > 0 { times[type] = max(times[type] ?? 0, seconds) }
    }
    guard let video = times["video"], let audio = times["audio"] else { return false }
    return abs(video - audio) > max(3, 0.01 * max(video, audio))
  }
  static func failure(_ output: String) -> String {
    let text = output.lowercased()
    if text.contains("failed to resolve") || text.contains("connection reset") {
      return "The connection was interrupted. Check your network and try again."
    }
    if text.contains("sign in") || text.contains("private video") {
      return "This video requires sign-in or restricted access. Try a public video."
    }
    if text.contains("403") {
      return "The site refused the stream (HTTP 403). Update yt-dlp and try again."
    }
    if text.contains("429") { return "The site is limiting requests (HTTP 429). Try again later." }
    if text.contains("no space left") { return "The destination is full. Choose another folder." }
    if text.contains("permission denied") || text.contains("operation not permitted") {
      return "UDM cannot write here. Choose another folder or check folder access."
    }
    if text.contains("timed out") || text.contains("network is unreachable") {
      return "Network connection failed. Check your connection and retry."
    }
    if text.contains("requested format") { return "This quality is unavailable. Try Best video." }
    if text.contains("video unavailable") {
      return "This video is unavailable. Check it in your browser."
    }
    if text.contains("unsupported url") {
      return "Unsupported page. Paste a direct video link or a supported video page."
    }
    return "Export failed. Check the link and update yt-dlp and FFmpeg."
  }
  var heightLimit: Int? { format.audio ? nil : Int(quality.dropLast()) }
  var valid: Bool {
    guard let u = URL(string: link), ["http", "https"].contains(u.scheme?.lowercased() ?? ""),
      u.user == nil, u.password == nil, u.host != nil,
      link.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
    else { return false }
    return !clip || (start >= 0 && end > start)
  }
  static let paths = ["/opt/homebrew/bin/", "/usr/local/bin/"]
  static func find(_ tool: String) throws -> String {
    let local = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/Universal Download Manager/Tools/bin/yt-dlp"
    ).path
    if tool == "yt-dlp" && FileManager.default.isExecutableFile(atPath: local) { return local }
    guard let exe = paths.map({ $0 + tool }).first(where: FileManager.default.isExecutableFile)
    else { throw ExportError("Install or update " + tool + " to export media.") }
    return exe
  }
  func process(folder: URL) throws -> Process {
    guard valid else { throw NSError(domain: "Invalid URL or interval", code: 1) }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: try Self.find("yt-dlp"))
    let ffmpeg = try Self.find("ffmpeg")
    p.currentDirectoryURL = folder
    p.environment = [
      "PATH": Self.paths.joined(separator: ":") + ":/usr/bin:/bin", "HOME": NSHomeDirectory(),
      "LANG": "en_US.UTF-8",
    ]
    var args = [
      "--ignore-config", "--no-plugin-dirs", "--no-remote-components", "--no-overwrites",
      "--no-cache-dir", "--socket-timeout", "15", "--retries", "2",
      "--abort-on-unavailable-fragments", "--ffmpeg-location", ffmpeg, "--newline",
      "--progress-template", "download:UDM %(progress._percent_str)s", "--no-simulate",
      "--progress", "--print-to-file", "after_move:%(.{filepath,title})j", "finished.jsonl", "-o",
      "%(autonumber)05d.%(ext)s",
    ]
    if Self.youtubePage(link) { args += ["--check-formats"] }
    if playlist {
      args += ["--yes-playlist", "--playlist-items", "1:50"]
    } else {
      args += ["--no-playlist"]
    }
    if subtitles { args += ["--write-subs", "--sub-langs", "en.*,en", "--convert-subs", "srt"] }
    if format.audio {
      args += ["-f", "ba/b"]
    } else if let height = heightLimit {
      args += ["-f", "bv*[height<=?\(height)]+ba/b[height<=?\(height)]"]
    }
    if clip { args += ["--download-sections", "*\(start)-\(end)"] }
    // Use stdin so signed links are never exposed in the process argument list.
    p.arguments = args + ["--batch-file", "-"]
    let input = Pipe()
    p.standardInput = input
    guard link.utf8.count < 8192 else { throw NSError(domain: "Link too long", code: 3) }
    try input.fileHandleForWriting.write(contentsOf: Data((link + "\n").utf8))
    try input.fileHandleForWriting.close()
    return p
  }
}

final class MediaSession: ObservableObject {
  @Published var request = MediaRequest()
  @Published var progress = "Ready"
  @Published var running = false
  @Published var results = [URL]()
  private var task: MediaExport?
  private var cancelled = false
  func cancel() {
    cancelled = true
    task?.cancel()
    progress = "Stopping…"
  }
  func begin(_ destination: URL) {
    guard !running && request.valid else { return }
    let job = MediaExport { [weak self] message in
      DispatchQueue.main.async { [weak self] in
        if let self, self.running && !self.cancelled { self.progress = message }
      }
    }
    task = job
    running = true
    cancelled = false
    results = []
    progress = "Preparing media…"
    let settings = request
    DispatchQueue.global().async {
      let status: String
      do {
        try job.export(settings, to: destination)
        status =
          "Export complete · "
          + (job.saved.count == 1 ? job.saved[0].lastPathComponent : "\(job.saved.count) files")
      } catch let error as ExportError {
        status = error.localizedDescription
      } catch {
        status = "Could not export. Check the destination and installed media tools."
      }
      DispatchQueue.main.async {
        self.results = job.saved
        self.running = false
        self.task = nil
        self.progress = self.cancelled ? "Export stopped." : status
      }
    }
  }
}

struct MediaPanel: View {
  @ObservedObject var session: MediaSession
  @Environment(\.dismiss) var dismiss
  @AppStorage("folder") var folder = FileManager.default.urls(
    for: .downloadsDirectory, in: .userDomainMask)[0].path
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label("Media export", systemImage: "play.rectangle.fill").font(.title2.bold())
      Text(
        "Use public media you have permission to download. Encrypted or protected streams are unsupported."
      ).foregroundStyle(.secondary)
      Group {
        TextField("Direct video, HLS, DASH or supported page URL", text: $session.request.link)
          .textFieldStyle(.roundedBorder)
        HStack {
          Picker("Format", selection: $session.request.format) {
            ForEach(MediaFormat.allCases, id: \.self) { Text($0.rawValue).tag($0) }
          }
          if !session.request.format.audio {
            Picker("Quality", selection: $session.request.quality) {
              ForEach(MediaRequest.qualities, id: \.self) { Text($0) }
            }
          }
        }
        Text(session.request.format.detail).font(.caption).foregroundStyle(.secondary)
        Toggle("Include available English subtitles", isOn: $session.request.subtitles)
        Toggle("Include playlist (first 50 items)", isOn: $session.request.playlist)
        Toggle("Export a clip", isOn: $session.request.clip)
        if session.request.clip {
          HStack {
            TextField("Start (seconds)", value: $session.request.start, format: .number)
            TextField("End (seconds)", value: $session.request.end, format: .number)
          }.textFieldStyle(.roundedBorder)
        }
        HStack {
          Text(folder).lineLimit(1).truncationMode(.middle)
          Spacer()
          Button("Choose…") {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            if panel.runModal() == .OK, let url = panel.url { folder = url.path }
          }
        }
      }.disabled(session.running)
      Text(
        "Exports run separately from queue speed limits and schedules. Keep UDM open until the export finishes."
      ).font(.caption).foregroundStyle(.secondary)
      Divider()
      Text(session.progress).font(.callout).fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
      HStack {
        if session.running { ProgressView().controlSize(.small) }
        Spacer()
        if !session.results.isEmpty {
          Button("Show in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting(session.results)
          }
        }
        Button(session.running ? "Hide" : "Close") { dismiss() }
        if session.running {
          Button("Stop") { session.cancel() }
        } else {
          Button("Export") { session.begin(URL(fileURLWithPath: folder)) }.disabled(
            !session.request.valid
          ).buttonStyle(.borderedProminent)
        }
      }
    }.padding(24).frame(width: 560)
  }
}
