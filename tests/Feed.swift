import Foundation
import CryptoKit
@main struct TestFeed {
  static func main() throws {
    let key = Curve25519.Signing.PrivateKey()
    let value = String(repeating:"a",count:64)
    let body = Data(("UDM-macOS-arm64.dmg\n0.10.0\n"+value).utf8)
    let signature = try key.signature(for:body).base64EncodedString()
    let publicKey = key.publicKey.rawRepresentation
    let feed = ReleaseFeed(version:"0.10.0",sha256:value,signature:signature)
    precondition(feed.accepts(after:"0.9.1",key:publicKey))
    precondition(!feed.accepts(after:"0.10.0",key:publicKey))
    precondition(!feed.accepts(after:"1.0.0",key:publicKey))
    precondition(!feed.accepts(after:"0.9.1"))
    precondition(!ReleaseFeed(version:"1.10.0",sha256:value,signature:signature).accepts(after:"0.1.0",key:publicKey))
    precondition(!ReleaseFeed(version:"0.10.0",sha256:String(repeating:"b",count:64),signature:signature).accepts(after:"0.1.0",key:publicKey))
    precondition(ReleaseFeed.parts("../0.9.1")==nil)
    if CommandLine.arguments.count == 2 {
      let data=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
      let record=try JSONDecoder().decode(ReleaseFeed.self,from:data)
      precondition(record.accepts(after:"0.2.0"))
    }
    print("PASS signed release validation and rollback refusal")
  }
}
