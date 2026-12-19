import Foundation

// Both native hosts and the app independently validate an entire review request.
struct BrowserRequest: Decodable {
  let version: Int
  let request: String
  let media: Bool
  let url: String?
  let urls: [String]?

  static func valid(_ links: [String], media: Bool) -> Bool {
    guard (1...(media ? 1 : 100)).contains(links.count),
          links.reduce(0, { $0 + $1.utf8.count }) <= 24576,
          Set(links).count == links.count else { return false }
    return links.allSatisfy { text in
      guard text.utf8.count <= 8192, !text.contains(where: {$0.isWhitespace}),
            text.rangeOfCharacter(from:.controlCharacters) == nil,
            let parsed = URL(string:text), ["https","http"].contains(parsed.scheme?.lowercased() ?? ""),
            let host = parsed.host, !host.isEmpty, parsed.user == nil, parsed.password == nil else { return false }
      return true
    }
  }

  var target: URL? {
    let links: [String]
    switch (version, url, urls) {
    case (1, let single?, nil): links = [single]
    case (2, nil, let batch?) where !media: links = batch
    default: return nil
    }
    guard UUID(uuidString:request) != nil, Self.valid(links,media:media) else { return nil }
    var parts = URLComponents()
    parts.scheme = "udm"
    parts.host = media ? "media" : "add"
    parts.queryItems = links.map { URLQueryItem(name:"url",value:$0) }
      + [URLQueryItem(name:"request",value:request)]
    return parts.url
  }
}
