import Foundation

@main struct PlanChecks {
  static func main() async throws {
    let sample="https://files.example/a.zip"
    let links=[sample,sample+"?a=b&c=d"]
    let video="https://www.youtube.com/watch?v=sample"
    precondition(DownloadMode.clipboard("plain text")=="" && DownloadMode.clipboard(video)==video)
    precondition(DownloadMode.clipboard("https://user:pass@example.com")=="")
    precondition(DownloadMode.clipboard(sample+" "+video)==sample+"\n"+video)
    for url in [video,"https://youtu.be/sample","https://vimeo.com/1234","https://example.org/song.MP3?x=1","https://example.org/movie.mp4","https://example.org/watch.m3u8"] {
      precondition(DownloadMode.auto.usesMedia([url],replacing:false))
      precondition(!DownloadMode.file.usesMedia([url],replacing:false))
      precondition(!DownloadMode.auto.usesMedia([url],replacing:true))
    }
    precondition(!DownloadMode.auto.usesMedia([sample],replacing:false))
    precondition(!DownloadMode.auto.usesMedia([video,sample],replacing:false))
    precondition(DownloadMode.media.usesMedia([sample],replacing:false))
    precondition(DownloadMode.audio("https://example.org/file.M4A?key=1"))
    let plan=LinkPlan((links+[sample+"#section"]).joined(separator:"\n"))
    precondition(plan.repeats==1 && plan.links==links)
    let batch=BrowserRequest(version:2,request:UUID().uuidString,media:false,url:nil,urls:links)
    let parts = URLComponents(url:batch.target!,resolvingAgainstBaseURL:false)!
    precondition(parts.queryItems!.filter{$0.name=="url"}.compactMap{$0.value}==links)
    precondition(!BrowserRequest.valid(links,media:true))
    precondition(!BrowserRequest.valid([sample,"file:///private"],media:false))
    precondition(!BrowserRequest.valid([sample,"http://name:password@example.org"],media:false))
    precondition(!BrowserRequest.valid((0...100).map{sample+String($0)},media:false))
    precondition(LinkPlan.category("archive.TAR.GZ")=="Archives")
    precondition(LinkPlan.category("weights.gguf")=="Models")
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:false)
    defer { try? FileManager.default.removeItem(at:root) }
    let folder=root.appendingPathComponent("Archives")
    try LinkPlan.prepare([folder])
    let sym=root.appendingPathComponent("Documents")
    try FileManager.default.createSymbolicLink(at:sym,withDestinationURL:folder)
    do {try LinkPlan.prepare([sym]);fatalError("Accepted symlink")} catch {}
    if CommandLine.arguments.count==2 {
      let base=CommandLine.arguments[1]
      let result=try await LinkCheck.inspect(URL(string:base+"/file")!)
      precondition(result.name=="sample.zip" && result.detail.contains("Resume likely"))
      let redirect=try await LinkCheck.inspect(URL(string:base+"/redirect")!)
      precondition(redirect.detail.contains("Redirect"))
    }
    print("PASS batch validation, link planning and categories")
  }
}
