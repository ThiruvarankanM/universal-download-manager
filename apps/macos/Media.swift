import SwiftUI
import Darwin

struct MediaRequest {
 var link=""
 var format="Best video"
 var subtitles=false
 var playlist=false
 var clip=false
 var start=0
 var end=30
 static let formats=["Best video","1080p","720p","480p","Audio · M4A","Audio · MP3"]
 var valid:Bool{
 guard let u=URL(string:link),["http","https"].contains(u.scheme?.lowercased() ?? ""),u.user==nil,u.password==nil,u.host != nil,link.rangeOfCharacter(from:.whitespacesAndNewlines)==nil else{return false}
 return !clip || (start>=0 && end>start)
 }
 func process(folder:URL)throws->Process{
 guard valid else{throw NSError(domain:"Invalid URL or interval",code:1)}
 let paths=["/opt/homebrew/bin/","/usr/local/bin/"]
 func find(_ tool:String)throws->String{
 guard let exe=paths.map({$0+tool}).first(where:FileManager.default.isExecutableFile) else{throw NSError(domain:"Missing "+tool,code:2)}
 return exe
 }
 let p=Process()
 p.executableURL=URL(fileURLWithPath:try find("yt-dlp"))
 let ffmpeg=try find("ffmpeg")
 p.currentDirectoryURL=folder
 p.environment=["PATH":paths.joined(separator:":")+":/usr/bin:/bin","HOME":NSHomeDirectory(),"LANG":"en_US.UTF-8"]
 var args=["--ignore-config","--no-plugin-dirs","--no-remote-components","--no-overwrites","--restrict-filenames","--no-cache-dir","--socket-timeout","15","--retries","2","--abort-on-unavailable-fragments","--ffmpeg-location",ffmpeg,"--newline","--progress-template","download:UDM %(progress._percent_str)s","-o","%(title).100s [%(id).40s].%(ext)s"]
 if playlist{args+=["--yes-playlist","--playlist-items","1:50"]}else{args+=["--no-playlist"]}
 if subtitles{args+=["--write-subs","--sub-langs","en.*,en","--convert-subs","srt"]}
 if format.hasPrefix("Audio"){args+=["-x","--audio-format",format.hasSuffix("MP3") ? "mp3":"m4a"]}
 else if let height=Int(format.dropLast()){args+=["-f","bv*[height<=\(height)]+ba/b[height<=\(height)]"]}
 if clip{args+=["--download-sections","*\(start)-\(end)"]}
 // Use stdin so signed links are never exposed in the process argument list.
 p.arguments=args+["--batch-file","-"]
 let input=Pipe()
 p.standardInput=input
 guard link.utf8.count<8192 else{throw NSError(domain:"Link too long",code:3)}
 try input.fileHandleForWriting.write(contentsOf:Data((link+"\n").utf8))
 try input.fileHandleForWriting.close()
 return p
 }
}

final class MediaSession:ObservableObject{
 @Published var request=MediaRequest()
 @Published var progress="Ready"
 @Published var running=false
 @Published var result:URL?
 private var task:Process?
 private var cancelled=false
 func cancel(){cancelled=true;task?.interrupt();progress="Stopping…"}
 func begin(_ destination:URL){
 guard !running && request.valid else{return}
 let folder=destination.appendingPathComponent("UDM Media "+String(UUID().uuidString.prefix(8)))
 do{
 try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
 let p=try request.process(folder:folder)
 let pipe=Pipe()
 p.standardOutput=pipe
 p.standardError=pipe
 p.terminationHandler={ [weak self] proc in
 DispatchQueue.main.async{
 guard let self else{return}
 self.running=false;self.task=nil
 let files=(try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []
 let usable=files.contains{!["part","ytdl","srt","vtt","tmp"].contains($0.pathExtension)}
 self.progress=self.cancelled ? "Stopped. Check the folder for unfinished files." : proc.terminationStatus==0 && usable ? "Export complete":"Could not finish. Check the link, supported format and available space."
 self.result=folder
 }
 }
 try p.run()
 self.task=p;running=true;cancelled=false;result=nil;progress="Preparing media…"
 DispatchQueue.global().async{
 while true{
 let chunk=pipe.fileHandleForReading.availableData
 if chunk.isEmpty{break}
 for line in String(decoding:chunk,as:UTF8.self).split(separator:"\n") where line.hasPrefix("UDM "){
 let percent=line.dropFirst(4).filter{"0123456789.%".contains($0)}
 if !percent.isEmpty{DispatchQueue.main.async{if self.task===p && !self.cancelled{self.progress="Downloading · "+percent}}}
 }
 }
 }
 }catch{progress="Check the folder and install yt-dlp and FFmpeg with Homebrew.";result=nil}
 }
}

struct MediaPanel:View{
 @ObservedObject var session:MediaSession
 @Environment(\.dismiss) var dismiss
 @AppStorage("folder") var folder=FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask)[0].path
 var body:some View{
 VStack(alignment:.leading,spacing:16){
 Label("Media export",systemImage:"play.rectangle.fill").font(.title2.bold())
 Text("Use public media you have permission to download. Encrypted or protected streams are unsupported.").foregroundStyle(.secondary)
 Group{
 TextField("Direct video, HLS, DASH or supported page URL",text:$session.request.link).textFieldStyle(.roundedBorder)
 Picker("Output",selection:$session.request.format){ForEach(MediaRequest.formats,id:\.self){Text($0)}}
 Toggle("Include available English subtitles",isOn:$session.request.subtitles)
 Toggle("Include playlist (first 50 items)",isOn:$session.request.playlist)
 Toggle("Export a clip",isOn:$session.request.clip)
 if session.request.clip{
 HStack{TextField("Start (seconds)",value:$session.request.start,format:.number);TextField("End (seconds)",value:$session.request.end,format:.number)}.textFieldStyle(.roundedBorder)
 }
 HStack{Text(folder).lineLimit(1).truncationMode(.middle);Spacer();Button("Choose…"){let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;if panel.runModal() == .OK,let url=panel.url{folder=url.path}}}
 }.disabled(session.running)
 Text("Exports run separately from queue speed limits and schedules. Keep UDM open until the export finishes.").font(.caption).foregroundStyle(.secondary)
 Divider()
 HStack{
 if session.running{ProgressView().controlSize(.small)}
 Text(session.progress).font(.callout)
 Spacer()
 if let result=session.result{Button("Show files"){NSWorkspace.shared.open(result)}}
 Button(session.running ? "Hide":"Close"){dismiss()}
 if session.running{Button("Stop"){session.cancel()}}else{
 Button("Export"){session.begin(URL(fileURLWithPath:folder))}.disabled(!session.request.valid).buttonStyle(.borderedProminent)
 }
 }
 }.padding(24).frame(width:560)
 }
}
