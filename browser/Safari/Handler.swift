import AppKit
import SafariServices

@objc(ReviewHandler)
final class ReviewHandler: NSObject, NSExtensionRequestHandling {
  func beginRequest(with context: NSExtensionContext) {
    func reply(_ message: [String:String]) {
      let result = NSExtensionItem()
      result.userInfo = [SFExtensionMessageKey: message]
      context.completeRequest(returningItems: [result])
    }
    guard let item = context.inputItems.first as? NSExtensionItem,
          let message = item.userInfo?[SFExtensionMessageKey] as? [String:Any],
          message["version"] as? Int == 1,
          let request = message["request"] as? String, UUID(uuidString:request) != nil,
          let media = message["media"] as? Bool,
          let raw = message["url"] as? String, raw.utf8.count <= 8192,
          !raw.contains(where:{$0.isWhitespace}),
          let url = URL(string:raw), ["http","https"].contains(url.scheme?.lowercased() ?? ""),
          url.host != nil, url.user == nil, url.password == nil
    else { reply(["error":"Invalid link"]); return }
    var link = URLComponents()
    link.scheme = "udm"
    link.host = media ? "media" : "add"
    link.queryItems = [URLQueryItem(name:"url",value:raw),URLQueryItem(name:"request",value:request)]
    let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    guard let target = link.url, app.pathExtension == "app" else {
      reply(["error":"Missing app"]); return
    }
    NSWorkspace.shared.open([target],withApplicationAt:app,configuration:.init()) { _,error in
      reply(error == nil ? ["review":request] : ["error":"Launch failed"])
    }
  }
}
