import SwiftUI
struct Sparkline:View{
 let samples:[Int]
 var body:some View{
 Canvas{ctx,size in
 let top=Double(max(1,samples.max() ?? 1))
 var line=Path()
 for (i,n) in samples.enumerated(){
 let p=CGPoint(x:size.width*CGFloat(i)/CGFloat(samples.count-1),y:size.height-2-(size.height-4)*Double(n)/top)
 if i==0{line.move(to:p)}else{line.addLine(to:p)}
 }
 var fill=line;fill.addLine(to:CGPoint(x:size.width,y:size.height));fill.addLine(to:CGPoint(x:0,y:size.height));fill.closeSubpath()
 ctx.fill(fill,with:.linearGradient(Gradient(colors:[.cyan.opacity(0.34),.blue.opacity(0.01)]),startPoint:.zero,endPoint:CGPoint(x:0,y:size.height)))
 ctx.stroke(line,with:.color(.blue),lineWidth:1.75)
 }.accessibilityLabel("Transfer speed over the last 50 seconds")
 }
}
struct Library:View{
 @ObservedObject var m:Manager
 var body:some View{
 VStack(spacing:12){
 HStack(spacing:10){
 Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:42,height:42)
 VStack(alignment:.leading){Text("UDM").font(.system(size:19,weight:.bold,design:.rounded));Text("Download Manager").font(.caption).foregroundStyle(.secondary)}
 Spacer()
 }.padding(.leading,12)
 List(selection:$m.scope){
 Section("Library"){
 ForEach(Scope.allCases){s in
 Label(s.rawValue,systemImage:s.icon).badge(m.jobs.filter(s.accepts).count).tag(s)
 }
 }
 }.listStyle(.sidebar)
 VStack(alignment:.leading,spacing:8){
 HStack{Label("Speed",systemImage:"arrow.down");Spacer();Text(bytes(m.speed)+"/s").monospacedDigit().bold()}.font(.caption)
 Sparkline(samples:m.history).frame(height:45)
 Divider()
 Button{m.panel = .settings}label:{HStack{Image(systemName:"slider.horizontal.3");Text(m.policy.limit>0 ? bytes(m.policy.limit)+"/s limit":"No speed limit");Spacer();Image(systemName:"chevron.right")}}.buttonStyle(.plain).foregroundStyle(.secondary).font(.caption)
 }.padding(14)
 }.padding(.top,10).navigationSplitViewColumnWidth(min:185,ideal:205,max:260)
 }
}
struct TransferRow:View{
 @ObservedObject var m:Manager
 let job:Download
 var body:some View{
 HStack(spacing:12){
 Image(systemName:job.symbol).font(.system(size:21,weight:.medium)).foregroundStyle(job.tint).frame(width:42,height:46).background(job.tint.opacity(0.1),in:RoundedRectangle(cornerRadius:10))
 VStack(alignment:.leading,spacing:6){
 HStack{Text(job.name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle);Spacer();Text(job.label).font(.caption.weight(.medium)).foregroundStyle(job.tint)}
 if !job.complete{
 ProgressView(value:job.fraction).progressViewStyle(.linear).tint(job.tint)
 }
 HStack{
 Text(job.host).lineLimit(1)
 Text("·")
 Text(job.complete ? bytes(job.done):job.progress)
 Spacer()
 if job.speed>0 {Text(bytes(job.speed)+"/s").foregroundStyle(.primary);Text(job.remaining)}
 }.font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
 }
 Group{
 if job.complete{Button{m.reveal(job)}label:{Image(systemName:"folder")}.help("Show in Finder")}
 else if job.canPause{Button{m.action("pause",job)}label:{Image(systemName:"pause.fill")}.help("Pause")}
 else if job.canResume{Button{m.action("resume",job)}label:{Image(systemName:"play.fill")}.help("Resume")}
 else{ProgressView().controlSize(.small)}
 }.buttonStyle(.borderless).frame(width:24)
 }.padding(.vertical,9).padding(.horizontal,6).contentShape(Rectangle())
 }
}
struct Actions:View{
 @ObservedObject var m:Manager
 let j:Download
 var body:some View{
 if j.canPause{Button("Pause"){m.action("pause",j)}}
 if j.canResume{Button("Resume"){m.action("resume",j)}}
 if !j.complete{Button("Move to front"){m.action("first",j)}}
 if j.complete{Button("Show in Finder"){m.reveal(j)}}
 if !j.digest.isEmpty{Button("Copy SHA-256"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(j.digest,forType:.string)}}
 if j.canResume{Button("Replace link in new download…"){m.add()}}
 Divider()
 Button(j.complete ? "Remove from history":"Discard download…",role:.destructive){m.removal=j}.disabled(j.busy)
 }
}
