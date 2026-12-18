import SwiftUI
import UserNotifications
struct AddPanel:View{
 @ObservedObject var m:Manager
 @Environment(\.dismiss) var dismiss
 @AppStorage("folder") var folder=FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask)[0].path
 @State var hash=""
 @State var name=""
 var urls:[String]{m.input.split(whereSeparator:{$0.isWhitespace}).map(String.init)}
 var valid:Bool{!urls.isEmpty && urls.count<=100 && Set(urls).count==urls.count && urls.allSatisfy{
 guard let u=URL(string:$0),["http","https"].contains(u.scheme?.lowercased() ?? ""),u.host != nil,u.user==nil,u.password==nil else{return false}
 return true
 } && (urls.count>1 || hash.isEmpty || hash.range(of:"^[a-fA-F0-9]{64}$",options:.regularExpression) != nil)}
 var files:[URL]{
 var taken=Set(m.jobs.map{$0.path.lowercased()})
 return urls.prefix(100).map{link in
 let base=urls.count==1 && !name.isEmpty ? name:(URL(string:link)?.lastPathComponent ?? "")
 let url=unused(base,in:URL(fileURLWithPath:folder),taken:taken)
 taken.insert(url.path.lowercased());return url
 }
 }
}
extension AddPanel{
 func choose(){
 let p=NSOpenPanel();p.canChooseDirectories=true;p.canChooseFiles=false;p.canCreateDirectories=true
 if p.runModal() == .OK,let url=p.url{folder=url.path}
 }
 func submit(){
 guard valid else{return}
 let paths=files
 for (i,link) in urls.enumerated(){
 m.send(["op":"add","url":link,"path":paths[i].path,"hash":paths.count==1 ? hash:""])
 }
 m.scope = .all;m.search="";m.input="";dismiss()
 }
 var destination:some View{
 HStack{
 Image(systemName:"folder.fill").foregroundStyle(.blue)
 Text(folder).lineLimit(1).truncationMode(.middle)
 Spacer()
 Button("Choose…"){choose()}
 }
 }
}
extension AddPanel{
 var body:some View{
 VStack(alignment:.leading,spacing:14){
 HStack{Text("Add downloads").font(.title2.bold());Spacer();Button("Paste"){m.input=NSPasteboard.general.string(forType:.string) ?? ""}}
 Text("HTTP or HTTPS links · One per line").foregroundStyle(.secondary)
 TextEditor(text:$m.input).font(.system(.body,design:.monospaced)).frame(height:85).padding(6).background(Color(nsColor:.textBackgroundColor),in:RoundedRectangle(cornerRadius:8)).overlay(RoundedRectangle(cornerRadius:8).stroke(.quaternary))
 if urls.count<=1{
 TextField("File name (optional)",text:$name).textFieldStyle(.roundedBorder)
 TextField("Expected SHA-256 (optional)",text:$hash).textFieldStyle(.roundedBorder)
 }
 destination
 if !urls.isEmpty{
 if valid{
 ScrollView{
 VStack(alignment:.leading,spacing:4){ForEach(files,id:\.self){url in Label(url.lastPathComponent,systemImage:"doc").lineLimit(1)}}.frame(maxWidth:.infinity,alignment:.leading)
 }.frame(height:min(98,CGFloat(urls.count*22))).foregroundStyle(.secondary)
 }else{
 Text("Check the links and digest. Use up to 100 unique direct links without embedded credentials.").foregroundStyle(.orange).font(.callout)
 }
 }
 Divider()
 HStack{
 Text("Existing files are kept.").font(.caption).foregroundStyle(.secondary)
 Spacer()
 Button("Cancel"){m.input="";dismiss()}.keyboardShortcut(.cancelAction)
 Button(urls.count>1 ? "Add \(urls.count) downloads":"Download"){submit()}.keyboardShortcut(.defaultAction).disabled(!valid || !m.ready)
 }
 }.padding(24).frame(width:530)
 }
}
