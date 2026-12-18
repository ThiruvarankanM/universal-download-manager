import SwiftUI
struct Policy: Codable, Equatable {
 var slots=3, streams=4, limit=0, start=0, end=0
 var hold=false
}
struct Snapshot:Decodable {let jobs:[Download];let policy:Policy;let allowed:Bool}
struct Download:Decodable,Identifiable {
 let id,host,path,state,note,expected,digest,tag:String
 let total:Int?
 let done,speed,queued,cap,retry_at:Int
 var file:URL { URL(fileURLWithPath:path) }
 var name:String { file.lastPathComponent }
 var busy:Bool {["downloading","pausing","verifying","finalizing"].contains(state)}
 var complete:Bool{state=="complete"}
 var canPause:Bool{["queued","downloading","waiting"].contains(state)}
 var canResume:Bool{["paused","failed"].contains(state)}
 var partial:Bool{!tag.isEmpty}
}
