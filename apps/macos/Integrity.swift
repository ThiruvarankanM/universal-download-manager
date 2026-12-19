import SwiftUI
import CryptoKit

enum Integrity {
  static func check(_ url: URL, digest: String) throws -> Bool {
    let properties = try url.resourceValues(forKeys: [.isRegularFileKey,.isSymbolicLinkKey])
    guard properties.isRegularFile == true, properties.isSymbolicLink != true else { throw CocoaError(.fileReadUnknown) }
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    var hash = SHA256()
    while let block = try file.read(upToCount: 1048576), !block.isEmpty {
      try Task.checkCancellation()
      hash.update(data: block)
    }
    return hash.finalize().map { String(format:"%02x", $0) }.joined() == digest
  }
}
extension Manager {
  func verify(_ job: Download) {
    guard job.complete, !job.digest.isEmpty, checking.insert(job.id).inserted else { return }
    results[job.id] = nil
    Task { @MainActor in
      defer { checking.remove(job.id) }
      do {
        let ok = try await Task.detached(priority:.utility) {
          try Integrity.check(job.file,digest:job.digest)
        }.value
        results[job.id] = ok ? "Matches the saved SHA-256." : "File changed since download."
      } catch { results[job.id] = "File missing or unreadable." }
    }
  }
  func repair(_ job: Download) {
    let panel = NSSavePanel()
    panel.directoryURL = job.file.deletingLastPathComponent()
    let base = job.file.deletingPathExtension().lastPathComponent
    let ext = job.file.pathExtension
    panel.nameFieldStringValue = base + " (repaired)" + (ext.isEmpty ? "" : "." + ext)
    panel.message = "Save a new copy. UDM will check saved blocks, download missing data and verify the result. The original stays in place."
    panel.prompt = "Repair"
    guard panel.runModal() == .OK, let path = panel.url?.path else { return }
    send(["op":"repair","id":job.id,"path":path])
  }
}
