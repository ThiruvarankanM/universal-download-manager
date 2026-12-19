import Foundation

struct ModelSnapshot: Decodable {
  struct Asset: Decodable, Identifiable {
    struct Large: Decodable { let sha256: String? }
    let rfilename: String
    let size: Int?
    let lfs: Large?
    var id: String { rfilename }
    var safe: Bool {
      let names = rfilename.components(separatedBy: "/")
      return names.count <= 24
        && names.allSatisfy {
          !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains(":") && !$0.contains("\\")
            && $0.utf8.count <= 240 && $0.rangeOfCharacter(from: .controlCharacters) == nil
        } && (size ?? 0) >= 0
    }
  }
  let sha: String
  let siblings: [Asset]
  static func valid(_ id: String) -> Bool {
    id.utf8.count <= 170 && id.rangeOfCharacter(from: .controlCharacters) == nil
      && id.range(
        of: "^[a-zA-Z0-9_-][a-zA-Z0-9_.-]*(/[a-zA-Z0-9_-][a-zA-Z0-9_.-]*)?$",
        options: .regularExpression) != nil
  }
  static func load(_ id: String) async throws -> ModelSnapshot {
    guard valid(id),
      let url = URL(string: "https://huggingface.co/api/models/" + id + "?blobs=true")
    else { throw URLError(.badURL) }
    let (data, r) = try await URLSession.shared.data(from: url)
    guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    let result = try JSONDecoder().decode(ModelSnapshot.self, from: data)
    guard result.sha.range(of: "^[a-f0-9]{40}$", options: .regularExpression) != nil else {
      throw URLError(.cannotParseResponse)
    }
    return result
  }
  func link(_ model: String, _ asset: Asset) -> URL {
    let base = URL(string: "https://huggingface.co/" + model + "/resolve/" + sha + "/")!
    return base.appendingPathComponent(asset.rfilename)
  }
}
