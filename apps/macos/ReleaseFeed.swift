import Foundation
import CryptoKit

struct ReleaseFeed: Codable {
  static let repo = "ThiruvarankanM/universal-download-manager"
  static let filename = "UDM-macOS-arm64.dmg"
  static let trustedKey = Data(base64Encoded:"khJAMO0Dmc4NfAWzJ7Qs4aCI3mbZ+pzKofdZM/hH6yU=")!
  let version, sha256, signature: String

  static func parts(_ version: String) -> [Int]? {
    let numbers = version.components(separatedBy:".").compactMap(Int.init)
    guard numbers.count == 3, numbers.allSatisfy({ $0 >= 0 }),
      numbers.map(String.init).joined(separator:".") == version else { return nil }
    return numbers
  }
  func accepts(after current:String, key:Data = trustedKey) -> Bool {
    guard let installed = Self.parts(current), let offered = Self.parts(version),
      installed.lexicographicallyPrecedes(offered),
      sha256.utf8.count == 64, sha256.allSatisfy({$0.isHexDigit}),
      let bytes = Data(base64Encoded:signature),
      let verifier = try? Curve25519.Signing.PublicKey(rawRepresentation:key)
    else { return false }
    let body = Data((Self.filename+"\n"+version+"\n"+sha256).utf8)
    return verifier.isValidSignature(bytes,for:body)
  }
  static func asset(_ version:String, _ name:String) -> URL {
    URL(string:"https://github.com/\(repo)/releases/download/v\(version)/\(name)")!
  }
  static func latest(after current:String) async throws -> Self? {
    struct Tag: Decodable { let tag_name:String; let draft:Bool }
    func fetch(_ url:URL) async throws -> Data {
      let (data,response) = try await URLSession.shared.data(for:URLRequest(url:url,timeoutInterval:15))
      guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 4_000_000
      else {throw URLError(.badServerResponse)}
      return data
    }
    let api = URL(string:"https://api.github.com/repos/\(repo)/releases?per_page=10")!
    let tags = try JSONDecoder().decode([Tag].self,from:try await fetch(api))
    guard let installed = parts(current) else { throw URLError(.cannotParseResponse) }
    let versions = tags.filter { !$0.draft && $0.tag_name.hasPrefix("v") }
      .compactMap { parts(String($0.tag_name.dropFirst())) }
    guard let newest = versions.max(by: { $0.lexicographicallyPrecedes($1) }),
          installed.lexicographicallyPrecedes(newest) else { return nil }
    let version = newest.map(String.init).joined(separator:".")
    let feed = try JSONDecoder().decode(Self.self,from:try await fetch(asset(version,"UDM-update.json")))
    guard feed.version == version, feed.accepts(after:current) else {throw URLError(.cannotDecodeContentData)}
    return feed
  }
}
