import AppKit

struct Input:Decodable { let version:Int; let url:String; let request:String;let media:Bool }
func read(_ count:Int)throws->Data{
 var data=Data()
 while data.count<count {
   guard let chunk=try FileHandle.standardInput.read(upToCount:count-data.count),!chunk.isEmpty else{throw CocoaError(.fileReadUnknown)}
   data.append(chunk)
 }
 return data
}
func respond(_ fields:[String:Any]){
 guard let data=try? JSONSerialization.data(withJSONObject:fields) else{exit(1)}
 var size=UInt32(data.count).littleEndian
 FileHandle.standardOutput.write(Data(bytes:&size,count:4)+data)
 exit(0)
}
func run() throws {
 let chromium="chrome-extension://gmdbaifeaaiecjapifhmgcjimfdenlci/"
 let firefox="udm@thiruvarankanm.github.io"
 let args=CommandLine.arguments.dropFirst()
 guard args.first==chromium || args.last==firefox else{respond(["error":"Unknown extension"]);return}
 let length=try read(4).withUnsafeBytes{Int(UInt32(littleEndian:$0.loadUnaligned(as:UInt32.self)))}
 guard length>0 && length<=32768 else{respond(["error":"Invalid length"]);return}
 let input=try JSONDecoder().decode(Input.self,from:read(length))
 guard input.version==1,UUID(uuidString:input.request) != nil,input.url.utf8.count<=8192,let u=URL(string:input.url),["https","http"].contains(u.scheme?.lowercased() ?? ""),u.user==nil,u.password==nil,u.host != nil,!input.url.contains(where:{$0.isWhitespace}) else{respond(["error":"Invalid link"]);return}
 var components=URLComponents()
 components.scheme="udm";components.host=input.media ? "media":"add"
 components.queryItems=[URLQueryItem(name:"url",value:input.url),URLQueryItem(name:"request",value:input.request)]
 guard let link=components.url else{respond(["error":"Cannot encode link"]);return}
 let app=URL(fileURLWithPath:CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
 NSWorkspace.shared.open([link],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration()){ _,error in
    if error == nil{respond(["review":input.request])}else{respond(["error":"Launch failed"])}
 }
 RunLoop.main.run(until:Date(timeIntervalSinceNow:10))
}
do{try run()}catch{respond(["error":"Cannot read request"])}

