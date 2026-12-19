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
          let data = try? JSONSerialization.data(withJSONObject:message), data.count <= 32768,
          let input = try? JSONDecoder().decode(BrowserRequest.self, from:data),
          let target = input.target
    else { reply(["error":"Invalid request"]); return }
    let request = input.request
    let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    guard app.pathExtension == "app" else {
      reply(["error":"Missing app"]); return
    }
    NSWorkspace.shared.open([target],withApplicationAt:app,configuration:.init()) { _,error in
      reply(error == nil ? ["review":request] : ["error":"Launch failed"])
    }
  }
}
