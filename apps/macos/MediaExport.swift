import Darwin
import Foundation

enum MediaFormat: String, CaseIterable {
  case mp4 = "MP4"
  case webm = "WebM"
  case mkv = "MKV"
  case mp3 = "MP3"
  case m4a = "M4A"
  var audio: Bool { self == .mp3 || self == .m4a }
  var ext: String { rawValue.lowercased() }
  var detail: String {
    switch self {
    case .mp4: return "QuickTime compatible · H.264 video and AAC audio"
    case .webm: return "Web video · VP9, VP8 or AV1 with Opus or Vorbis audio"
    case .mkv: return "Matroska · Keeps the downloaded video and audio codecs"
    case .mp3: return "Audio only · MP3"
    case .m4a: return "Audio only · AAC"
    }
  }
}

struct ExportError: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

final class MediaExport {
  private let lock = NSLock()
  private var stopped = false
  private var active: Process?
  private(set) var saved = [URL]()
  private let report: (String) -> Void
  init(report: @escaping (String) -> Void = { _ in }) { self.report = report }
  func cancel() {
    lock.withLock {
      stopped = true
      if let active, active.isRunning { active.terminate() }
    }
  }
  private func check() throws {
    if lock.withLock({ stopped }) { throw ExportError("Export stopped.") }
  }

  private func run(_ process: Process, download: Bool = false) throws {
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    try lock.withLock {
      if stopped { throw ExportError("Export stopped.") }
      try process.run()
      active = process
    }
    defer { lock.withLock { active = nil } }
    var tail = Data()
    while true {
      let chunk = pipe.fileHandleForReading.availableData
      if chunk.isEmpty { break }
      tail.append(chunk)
      if tail.count > 16384 { tail.removeFirst(tail.count - 16384) }
      if download {
        for line in String(decoding: chunk, as: UTF8.self).split(separator: "\n")
        where line.hasPrefix("UDM ") {
          let percent = line.dropFirst(4).filter { "0123456789.%".contains($0) }
          if !percent.isEmpty { report("Downloading · " + percent) }
        }
      }
    }
    process.waitUntilExit()
    try check()
    if process.terminationStatus != 0 {
      let text = String(decoding: tail, as: UTF8.self)
      if download || text.contains("No space left") {
        throw ExportError(MediaRequest.failure(text))
      }
      throw ExportError(
        "FFmpeg could not convert the file. Check disk space and the selected format.")
    }
  }

  private struct Item: Decodable {
    let filepath: String
    let title: String
  }
  func export(_ request: MediaRequest, to destination: URL) throws {
    let fm = FileManager.default
    let stage = destination.appendingPathComponent(".udm-" + UUID().uuidString, isDirectory: true)
    try fm.createDirectory(
      at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: stage) }
    let process = try request.process(folder: stage)
    var downloadFailure: ExportError?
    do { try run(process, download: true) } catch let error as ExportError {
      try check()
      guard request.playlist else { throw error }
      downloadFailure = error
    }
    // Only accept files reported by yt-dlp after merging, never fragments or metadata.
    let manifest = stage.appendingPathComponent("finished.jsonl")
    guard let records = try? Data(contentsOf: manifest), !records.isEmpty else {
      if let downloadFailure { throw downloadFailure }
      throw ExportError("No finished media was found. Check the link and try again.")
    }
    let files = try fm.contentsOfDirectory(at: stage, includingPropertiesForKeys: nil)
    let rows = records.split(separator: 10)
    for (index, row) in rows.enumerated() {
      try check()
      let item = try JSONDecoder().decode(Item.self, from: Data(row))
      let name = URL(fileURLWithPath: item.filepath).lastPathComponent
      guard name.range(of: #"^[0-9]+\.[A-Za-z0-9]+$"#, options: .regularExpression) != nil,
        let input = files.first(where: { $0.lastPathComponent == name })
      else { throw ExportError("Missing finished file.") }
      let key = input.deletingPathExtension().lastPathComponent
      let captions = files.filter {
        $0.lastPathComponent.hasPrefix(key + ".") && $0.pathExtension == "srt"
      }
      report("Preparing \(request.format.rawValue) · \(index+1) of \(rows.count)")
      try finish(
        input, title: item.title, format: request.format, captions: captions,
        destination: destination, stage: stage, heightLimit: request.heightLimit)
    }
    if let downloadFailure {
      throw ExportError("Playlist incomplete. " + downloadFailure.localizedDescription)
    }
  }

  static func cleanTitle(_ title: String) -> String {
    let clean = title.replacingOccurrences(
      of: #"[\p{Cc}\p{Cf}_/\\:*?"<>|\s]+"#, with: " ", options: .regularExpression
    )
    .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
    var result = ""
    for c in clean {
      if result.utf8.count + String(c).utf8.count > 180 { break }
      result.append(c)
    }
    return result.isEmpty ? "Media" : result.trimmingCharacters(in: .whitespaces)
  }

  func finish(
    _ input: URL, title: String, format: MediaFormat, captions: [URL], destination: URL, stage: URL,
    heightLimit: Int? = nil
  ) throws {
    try check()
    let info = try MediaRequest.tracks(input)
    let video = info.first(where: { $0["codec_type"] as? String == "video" })
    let audio = info.first(where: { $0["codec_type"] as? String == "audio" })
    guard format.audio ? audio != nil : video != nil else {
      throw ExportError("The requested track is unavailable. Choose another format.")
    }
    if MediaRequest.mismatch(info) {
      throw ExportError("Audio and video lengths differ. Retry the export.")
    }
    let v = video?["codec_name"] as? String ?? ""
    let a = audio?["codec_name"] as? String ?? ""
    let output = stage.appendingPathComponent(UUID().uuidString + "." + format.ext)
    var args = [
      "-v", "error", "-nostdin", "-n", "-xerror", "-protocol_whitelist", "file", "-i", input.path,
    ]
    args += format.audio ? ["-map", "0:a:0", "-vn"] : ["-map", "0:V:0", "-map", "0:a:0?"]
    args += ["-map_metadata", "-1", "-map_chapters", "-1"]
    let height = video?["height"] as? Int ?? 0
    let resize = heightLimit.map { height > $0 } ?? false
    if resize, let limit = heightLimit { args += ["-vf", "scale=-2:\(limit)"] }
    switch format {
    case .mp4:
      if !resize && v == "h264" && video?["pix_fmt"] as? String == "yuv420p" {
        args += ["-c:v", "copy"]
      } else {
        if !resize { args += ["-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2"] }
        args += ["-pix_fmt", "yuv420p", "-c:v", "libx264", "-preset", "veryfast", "-crf", "18"]
      }
      args += a == "aac" ? ["-c:a", "copy"] : ["-c:a", "aac", "-b:a", "192k"]
      args += ["-movflags", "+faststart"]
    case .webm:
      args +=
        !resize && ["vp8", "vp9", "av1"].contains(v)
        ? ["-c:v", "copy"]
        : ["-c:v", "libvpx-vp9", "-row-mt", "1", "-cpu-used", "4", "-crf", "28", "-b:v", "0"]
      args +=
        ["opus", "vorbis"].contains(a) ? ["-c:a", "copy"] : ["-c:a", "libopus", "-b:a", "160k"]
    case .mkv:
      args +=
        resize
        ? ["-c:v", "libx264", "-preset", "veryfast", "-crf", "18", "-c:a", "copy"] : ["-c", "copy"]
    case .m4a: args += a == "aac" ? ["-c:a", "copy"] : ["-c:a", "aac", "-b:a", "192k"]
    case .mp3: args += a == "mp3" ? ["-c:a", "copy"] : ["-c:a", "libmp3lame", "-q:a", "2"]
    }
    let converter = Process()
    converter.executableURL = URL(fileURLWithPath: try MediaRequest.find("ffmpeg"))
    converter.arguments = args + [output.path]
    try run(converter)
    let tracks = try MediaRequest.tracks(output)
    guard !MediaRequest.mismatch(tracks),
      format.audio || tracks.contains(where: { $0["codec_type"] as? String == "video" }),
      audio == nil || tracks.contains(where: { $0["codec_type"] as? String == "audio" })
    else {
      throw ExportError("Incomplete conversion. Try another format.")
    }
    try check()
    let base = Self.cleanTitle(title)
    let prefix = input.deletingPathExtension().lastPathComponent
    let parts =
      [(output, "." + format.ext)]
      + captions.map { ($0, String($0.lastPathComponent.dropFirst(prefix.count))) }
    for index in 1...10000 {
      let stem = index == 1 ? base : "\(base) (\(index))"
      let targets = parts.map { destination.appendingPathComponent(stem + $0.1) }
      if targets.contains(where: { FileManager.default.fileExists(atPath: $0.path) }) { continue }
      for (i, part) in parts.enumerated() {
        guard renamex_np(part.0.path, targets[i].path, UInt32(RENAME_EXCL)) == 0 else {
          throw ExportError("Could not save the export. Check folder access and available space.")
        }
        saved.append(targets[i])
      }
      return
    }
    throw ExportError("Too many files with the same name. Choose a different folder.")
  }
}
