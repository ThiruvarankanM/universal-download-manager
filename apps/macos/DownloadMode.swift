import Foundation

enum DownloadMode: String, CaseIterable {
  case auto = "Auto"
  case file = "File"
  case media = "Media"

  static func clipboard(_ text: String?) -> String {
    guard let text, text.utf8.count <= 32768 else { return "" }
    let links = LinkPlan(text).links
    guard BrowserRequest.valid(links, media: false),
      links.allSatisfy({
        $0.lowercased().hasPrefix("https://") || $0.lowercased().hasPrefix("http://")
      })
    else { return "" }
    return links.joined(separator: "\n")
  }

  static func audio(_ link: String) -> Bool {
    guard let u = URL(string: link) else { return false }
    return ["mp3", "m4a", "flac", "ogg", "opus", "wav", "aac"].contains(
      u.pathExtension.lowercased())
  }

  static func page(_ link: String) -> Bool {
    if MediaRequest.youtubePage(link) { return true }
    guard let u = URL(string: link), let host = u.host?.lowercased() else { return false }
    let parts = u.pathComponents
    switch host {
    case "vimeo.com", "www.vimeo.com", "player.vimeo.com":
      return parts.last.flatMap(Int.init) != nil
    case "www.dailymotion.com", "dailymotion.com": return u.path.hasPrefix("/video/")
    case "www.twitch.tv", "twitch.tv": return u.path.hasPrefix("/videos/")
    default: return ["m3u8", "mpd"].contains(u.pathExtension.lowercased())
    }
  }

  func usesMedia(_ links: [String], replacing: Bool) -> Bool {
    guard !replacing, links.count <= 1 else { return false }
    if self != .auto { return self == .media }
    guard let link = links.first, let u = URL(string: link) else { return false }
    return Self.page(link) || LinkPlan.category(u.lastPathComponent) == "Media"
  }
}
