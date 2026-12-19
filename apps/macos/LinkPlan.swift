import Foundation

struct LinkPlan {
  let links:[String]
  let repeats:Int

  init(_ raw:String) {
    var unique=Set<String>(), result=[String](), skipped=0
    for word in raw.split(whereSeparator: {$0.isWhitespace}) {
      let link=String(word)
      // A fragment is never part of an HTTP request. Preserve query order and escaping.
      let key=String(link.prefix(while: {$0 != "#"}))
      if unique.insert(key).inserted { result.append(link) } else {skipped += 1}
    }
    links=result
    repeats=skipped
  }

  static func category(_ name:String)->String {
    switch (name as NSString).pathExtension.lowercased() {
    case "zip","rar","7z","tar","gz","bz2","xz","zst","tgz","iso":return "Archives"
    case "dmg","pkg","exe","msi","deb","rpm","appimage","apk":return "Software"
    case "mp4","m4v","mkv","mov","avi","webm","mp3","m4a","wav","flac","ogg","opus","aac":return "Media"
    case "png","jpg","jpeg","webp","heic","gif","avif","svg":return "Images"
    case "pdf","doc","docx","xls","xlsx","ppt","pptx","csv","epub","txt","odt":return "Documents"
    case "gguf","safetensors","onnx","ckpt":return "Models"
    default:return "Other"
    }
  }

  static func prepare(_ directories:Set<URL>) throws {
    for directory in directories {
      let files=FileManager.default
      if !files.fileExists(atPath:directory.path) {
        try files.createDirectory(at:directory,withIntermediateDirectories:false)
      }
      let info=try directory.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
      guard info.isDirectory == true, info.isSymbolicLink != true else {
        throw CocoaError(.fileWriteNoPermission)
      }
    }
  }
}

final class LinkCheck:NSObject,URLSessionTaskDelegate {
  func urlSession(_ session:URLSession, task:URLSessionTask, willPerformHTTPRedirection response:HTTPURLResponse, newRequest request:URLRequest, completionHandler:@escaping @Sendable (URLRequest?) -> Void) {
    completionHandler(nil)
  }
  struct Result {
    let name:String?
    let detail:String
  }
  static func inspect(_ url:URL) async throws -> Result {
    let config=URLSessionConfiguration.ephemeral
    config.httpShouldSetCookies=false
    config.httpCookieStorage=nil
    config.urlCredentialStorage=nil
    config.urlCache=nil
    config.timeoutIntervalForResource=12
    let session=URLSession(configuration:config,delegate:LinkCheck(),delegateQueue:nil)
    defer {session.invalidateAndCancel()}
    var request=URLRequest(url:url)
    request.httpMethod="HEAD"
    request.setValue("identity",forHTTPHeaderField:"Accept-Encoding")
    let (_,response)=try await session.data(for:request)
    guard let http=response as? HTTPURLResponse else {throw URLError(.badServerResponse)}
    guard (200...299).contains(http.statusCode) else {
      let description=(300...399).contains(http.statusCode) ? "Redirect detected. No further requests sent." : "HTTP \(http.statusCode). The server may not support link checks."
      return Result(name:nil,detail:description)
    }
    if http.mimeType=="text/html" {return Result(name:nil,detail:"This looks like a web page. Check the direct link.")}
    let size=http.expectedContentLength
    let length=size<0 ? "Unknown size" : ByteCountFormatter.string(fromByteCount:size,countStyle:.file)
    let tag=http.value(forHTTPHeaderField:"ETag") ?? ""
    let ranges=http.value(forHTTPHeaderField:"Accept-Ranges")?.lowercased()=="bytes"
    let resume=ranges && tag.hasPrefix("\"") && tag.hasSuffix("\"") ? "Resume likely" : "Resume unconfirmed"
    let suggested=http.value(forHTTPHeaderField:"Content-Disposition") == nil ? nil : http.suggestedFilename
    return Result(name:suggested, detail:[length,http.mimeType ?? "Unknown type",resume].joined(separator:" · "))
  }
}
