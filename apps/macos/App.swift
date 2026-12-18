import SwiftUI
struct MainView:View{
 @ObservedObject var m:Manager
 var body:some View{
 NavigationSplitView{
 Library(m:m)
 }detail:{
 HStack(spacing:0){
 VStack(spacing:0){
 if !m.allowed{
 HStack{Label(m.policy.hold ? "Queue on hold":"Outside scheduled hours",systemImage:"clock");Spacer();Button(m.policy.hold ? "Continue":"Schedule…"){if m.policy.hold{m.toggleHold()}else{m.panel = .settings}}}.padding(10).background(.orange.opacity(0.12))
 }
 if m.filtered.isEmpty{EmptyLibrary(m:m)}
 else{
 List(selection:$m.selected){
 ForEach(m.filtered){job in
 TransferRow(m:m,job:job).tag(job.id).contextMenu{Actions(m:m,j:job)}
 }
 }.listStyle(.inset)
 }
 Divider()
 HStack{
 Text("\(m.filtered.count) of \(m.jobs.count) files");Spacer()
 Text("\(m.jobs.filter(\.busy).count) active")
 }.font(.caption).foregroundStyle(.secondary).padding(10)
 }.frame(minWidth:400)
 if m.inspector,let job=m.current{Divider();Inspector(m:m,j:job)}
 }
 .navigationTitle(m.scope.rawValue)
 .searchable(text:$m.search,prompt:"Name or host")
 .toolbar{controls}
 }
 .frame(minWidth:880,minHeight:540)
 .modifier(Interactions(m:m))
 }
}
extension Manager{
 func toggleHold(){var p=policy;p.hold.toggle();configure(p)}
}
extension MainView{
 @ToolbarContentBuilder var controls:some ToolbarContent{
 ToolbarItemGroup{
 Button{m.add()}label:{Label("Add links",systemImage:"plus")}.keyboardShortcut("n").help("Add downloads")
 Button{m.toggleHold()}label:{Label(m.policy.hold ? "Continue queue":"Hold queue",systemImage:m.policy.hold ? "play.fill":"pause.fill")}.help(m.policy.hold ? "Continue queue":"Hold queue")
 Button{m.panel = .settings}label:{Label("Settings",systemImage:"slider.horizontal.3")}.help("Transfer settings")
 Button{m.inspector.toggle()}label:{Label("Details",systemImage:"sidebar.right")}.help("Toggle details")
 }
 }
}
