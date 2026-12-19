import Foundation
import CryptoKit

let args = CommandLine.arguments
guard args.count == 2 || args.count == 5 else { fatalError("Use KEY [VERSION DMG OUTPUT]") }
let keyFile = URL(fileURLWithPath: args[1])
if args.count == 2 {
  umask(0o077)
  let key = Curve25519.Signing.PrivateKey()
  try key.rawRepresentation.write(to:keyFile, options:.withoutOverwriting)
  print(key.publicKey.rawRepresentation.base64EncodedString())
} else {
  let key = try Curve25519.Signing.PrivateKey(rawRepresentation:Data(contentsOf:keyFile))
  let image = try Data(contentsOf: URL(fileURLWithPath:args[3]),options:.mappedIfSafe)
  let digest = SHA256.hash(data:image).map {String(format:"%02x",$0)}.joined()
  let message = Data("UDM-macOS-arm64.dmg\n".utf8)
  let payload = message + Data((args[2]+"\n"+digest).utf8)
  let record = ["version":args[2],"sha256":digest,"signature":try key.signature(for:payload).base64EncodedString()]
  try JSONEncoder().encode(record).write(to:URL(fileURLWithPath:args[4]),options:.atomic)
}
