import SwiftUI
import UserNotifications

enum Panel:String,Identifiable {case add,settings;var id:String{rawValue}}
final class Manager:ObservableObject {
 static let shared=Manager()
 @Published var jobs=[Download]()
 @Published var policy=Policy()
 @Published var allowed=true
 @Published var panel:Panel?
 @Published var selected:String?
 @Published var search=""
 @Published var scope=Scope.all
 @Published var error=""
 @Published var input=""
 @Published var history=Array(repeating:0,count:50)
 @Published var ready=false
 @Published var inspector=true
 @Published var removal:Download?
 let profile=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Universal Download Manager")
 let process=Process()
 let commands=Pipe()
 private let writer=DispatchQueue(label:"udm.writer")
 var quitting=false
 var current:Download?{jobs.first{$0.id==selected}}
 var speed:Int{jobs.reduce(0){$0+$1.speed}}
 var filtered:[Download]{jobs.filter{scope.accepts($0) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.host.localizedCaseInsensitiveContains(search))}}
}
