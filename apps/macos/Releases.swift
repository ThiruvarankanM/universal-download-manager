import Foundation

struct Release: Decodable {
  struct Asset: Decodable, Identifiable {
    let id: Int
    let name: String
    let size: Int
    let browser_download_url: URL
    let digest: String?
    var hash: String {
      guard let digest, digest.hasPrefix("sha256:") else { return "" }
      return String(digest.dropFirst(7))
    }
  }
  let assets: [Asset]
  static func endpoint(_ value: String) -> URL? {
    guard let u = URL(string: value), u.host?.lowercased() == "github.com", u.scheme == "https"
    else { return nil }
    let components = u.path.split(separator: "/").map(String.init)
    guard (2...5).contains(components.count),
      components.allSatisfy({
        $0.range(of: "^[A-Za-z0-9_.-]+$", options: .regularExpression) != nil && $0 != ".."
          && $0 != "."
      })
    else { return nil }
    if components.count >= 3 && components[2] != "releases" { return nil }
    var target = "latest"
    if components.count == 4 && components[3] != "latest" { return nil }
    if components.count == 5 {
      guard components[3] == "tag" else { return nil }
      target = "tags/" + components[4]
    }
    return URL(
      string: "https://api.github.com/repos/" + components[0] + "/" + components[1] + "/releases/"
        + target)
  }
  static func load(_ url: URL) async throws -> [Asset] {
    var request = URLRequest(url: url, timeoutInterval: 15)
    request.setValue("UniversalDownloadManager", forHTTPHeaderField: "User-Agent")
    let (data, r) = try await URLSession.shared.data(for: request)
    guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    return try JSONDecoder().decode(Release.self, from: data).assets.filter {
      $0.browser_download_url.scheme == "https" && $0.browser_download_url.host == "github.com"
    }
  }
}
