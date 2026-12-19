import Foundation

@main struct PlanChecks {
  static func main() async throws {
    let sample="https://files.example/a.zip"
    let links=[sample,sample+"?a=b&c=d"]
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
