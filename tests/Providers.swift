import Foundation

@main struct Providers {
  static func main() throws {
    for name in ["org/../file", "org/", "a?x", "one\n", "/abs", "https://invalid"] {
      precondition(!ModelSnapshot.valid(name))
    }
    precondition(ModelSnapshot.valid("google-bert/bert-base-uncased"))
    for name in ["a/../b", "/file", "a//b", "x:y", "c\\d", "d/./j", "a\nb"] {
      precondition(!ModelSnapshot.Asset(rfilename: name, size: 1, lfs: nil).safe)
    }
    let sha = String(repeating: "a", count: 40)
    let model = ModelSnapshot(sha: sha, siblings: [])
    let asset = ModelSnapshot.Asset(rfilename: "test/sub folder/a#b", size: 3, lfs: nil)
    precondition(
      asset.safe
        && model.link("org/model", asset).absoluteString
          == "https://huggingface.co/org/model/resolve/\(sha)/test/sub%20folder/a%23b"
    )
    if CommandLine.arguments.count == 2 {
      let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
      let snapshot = try JSONDecoder().decode(ModelSnapshot.self, from: data)
      guard let config = snapshot.siblings.first(where: { $0.rfilename == "config.json" }) else {
        fatalError()
      }
      print(snapshot.link("google-bert/bert-base-uncased", config).absoluteString)
    }
  }
}
