import SwiftUI

struct Policy: Codable, Equatable {
  var slots = 3, streams = 4, limit = 0, start = 0, end = 0
  var hold = false
}
struct Snapshot: Decodable {
  let jobs: [Download]
  let policy: Policy
  let allowed: Bool
  let keychain: Bool
}
struct Download: Decodable, Identifiable {
  let id, host, path, state, note, expected, digest, tag: String
  let total: Int?
  let done, speed, queued, cap, retry_at, saved, active: Int
  let `protocol`:String
  var file: URL { URL(fileURLWithPath: path) }
  var name: String { file.lastPathComponent }
  var busy: Bool { ["downloading", "pausing", "verifying", "finalizing"].contains(state) }
  var complete: Bool { state == "complete" }
  var canPause: Bool { ["queued", "downloading", "waiting"].contains(state) }
  var canResume: Bool { ["paused", "failed"].contains(state) }
  var partial: Bool { !tag.isEmpty }
}
func bytes(_ n: Int) -> String {
  ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
}
extension Download {
  var fraction: Double { complete ? 1 : min(1, Double(done) / Double(max(total ?? 0, 1))) }
  var progress: String { bytes(done) + (total.map { " of " + bytes($0) } ?? "") }
  var remaining: String {
    guard let total, speed > 0, total > done else { return "" }
    let t = max(1, (total - done) / speed)
    return t >= 3600
      ? "\(t/3600)h \(t/60%60)m left" : t >= 60 ? "\(t/60)m \(t%60)s left" : "\(t)s left"
  }
}
extension Download {
  var label: String {
    switch state {
    case "complete": return expected.isEmpty ? "Downloaded" : "Verified"
    case "failed": return "Needs attention"
    case "waiting":
      return "Retry at "
        + Date(timeIntervalSince1970: Double(retry_at)).formatted(date: .omitted, time: .standard)
    case "queued": return "Queued"
    default: return state.capitalized
    }
  }
  var tint: Color {
    switch state {
    case "complete": return .green
    case "failed": return .orange
    case "paused", "queued", "waiting": return .secondary
    default: return .accentColor
    }
  }
  var symbol: String {
    switch file.pathExtension.lowercased() {
    case "zip", "tar", "gz", "7z", "rar": return "doc.zipper"
    case "pkg", "dmg", "iso": return "shippingbox"
    case "mp4", "mov", "m4v", "mkv": return "film"
    case "wav", "mp3", "flac": return "waveform"
    case "jpg", "png", "webp": return "photo"
    case "pdf", "txt", "csv": return "doc.text"
    default: return "doc"
    }
  }
}
enum Scope: String, CaseIterable, Identifiable {
  case all = "All downloads"
  case active = "Active"
  case queue = "Queued"
  case paused = "Paused"
  case failed = "Needs attention"
  case complete = "Completed"
  var id: String { rawValue }
  var icon: String {
    switch self {
    case .all: return "tray.full"
    case .active: return "arrow.down.circle"
    case .queue: return "clock"
    case .paused: return "pause.circle"
    case .failed: return "exclamationmark.circle"
    case .complete: return "checkmark.circle"
    }
  }
  func accepts(_ job: Download) -> Bool {
    switch self {
    case .all: return true
    case .active: return job.busy
    case .queue: return ["queued", "waiting"].contains(job.state)
    default: return job.state == String(describing: self)
    }
  }
}
func safeName(_ raw: String) -> String {
  let clean = raw.components(
    separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters)
  ).joined(separator: "-").trimmingCharacters(
    in: CharacterSet(charactersIn: ". ").union(.whitespacesAndNewlines))
  return clean.isEmpty ? "Download" : String(clean.prefix(160))
}
func unused(_ name: String, in folder: URL, taken: Set<String>) -> URL {
  let first = folder.appendingPathComponent(safeName(name))
  var file = first
  var i = 1
  while taken.contains(file.path.lowercased()) || FileManager.default.fileExists(atPath: file.path)
  {
    let stem = first.deletingPathExtension().lastPathComponent
    let suffix = first.pathExtension.isEmpty ? "" : "." + first.pathExtension
    file = folder.appendingPathComponent("\(stem) (\(i))\(suffix)")
    i += 1
  }
  return file
}
