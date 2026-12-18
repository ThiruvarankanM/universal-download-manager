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
