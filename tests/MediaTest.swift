import Foundation

@main struct MediaTest {
  static func main() throws {
    precondition(MediaRequest.youtubePage("https://www.youtube.com/watch?v=example"))
    precondition(!MediaRequest.youtubePage("https://notyoutube.com/watch?v=example"))
    precondition(MediaRequest.failure("HTTP Error 403: Forbidden").contains("403"))
    precondition(MediaRequest().format == .mp4)
    precondition(MediaExport.cleanTitle("  ../Test_தமிழ்: name  ") == "Test தமிழ் name")
    let root = URL(fileURLWithPath: CommandLine.arguments[1])
    precondition(MediaRequest.mismatchedTracks(root.appendingPathComponent("short.mp4")))
    precondition(!MediaRequest.mismatchedTracks(root.appendingPathComponent("video.mp4")))
    for (id, route) in [
      "video.mp4", "list.m3u8", "manifest.mpd", "video.mp4", "video.mp4", "playlist.html",
      "captions.html", "video.mp4", "video.mp4", "video.mp4", "video.mp4", "large.mp4",
    ].enumerated() {
      var r = MediaRequest()
      r.link = CommandLine.arguments[2] + route
      if id == 5 { r.playlist = true }
      if id == 6 { r.subtitles = true }
      if id == 7 { r.format = .mp3 }
      if id == 3 { r.format = .m4a }
      if id == 8 { r.format = .webm }
      if id == 9 { r.format = .mkv }
      if id == 11 { r.quality = "360p" }
      if id == 10 { r.quality = "480p" }
      if id == 4 {
        r.clip = true
        r.start = 0
        r.end = 2
      }
      let folder = root.appendingPathComponent("out" + String(id))
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
      let job = MediaExport()
      if id == 10 {
        try Data("original".utf8).write(to: folder.appendingPathComponent("video.mp4"))
      }
      try job.export(r, to: folder)
      precondition(!job.saved.isEmpty && job.saved[0].pathExtension == r.format.ext)
      if id == 10 {
        let original = try Data(contentsOf: folder.appendingPathComponent("video.mp4"))
        precondition(
          original == Data("original".utf8) && job.saved[0].lastPathComponent == "video (2).mp4")
      }
    }
  }
}
