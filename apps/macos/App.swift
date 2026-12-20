import SwiftUI

struct MainView: View {
  @ObservedObject var m: Manager
  var body: some View {
    NavigationSplitView {
      Library(m: m)
    } detail: {
      HStack(spacing: 0) {
        VStack(spacing: 0) {
          if !m.allowed {
            HStack {
              Label(
                m.policy.hold
                  ? "Queue on hold"
                  : m.networkHold ? "Waiting for an unmetered network" : "Outside scheduled hours",
                systemImage: "clock")
              Spacer()
              Button(m.policy.hold ? "Continue" : "Schedule…") {
                if m.policy.hold { m.toggleHold() } else { m.panel = .settings }
              }
            }.padding(10).background(.orange.opacity(0.12))
          }
          if m.filtered.isEmpty {
            EmptyLibrary(m: m)
          } else {
            List(selection: $m.selected) {
              ForEach(m.filtered) { job in
                TransferRow(m: m, job: job).tag(job.id).contextMenu { Actions(m: m, j: job) }
              }
            }.listStyle(.inset)
          }
          Divider()
          HStack {
            Text("\(m.filtered.count) of \(m.jobs.count) files")
            Spacer()
            Text("\(m.jobs.filter(\.busy).count) active")
          }.font(.caption).foregroundStyle(.secondary).padding(10)
        }.frame(minWidth: 400)
        if m.inspector, let job = m.current {
          Divider()
          Inspector(m: m, j: job)
        }
      }
      .navigationTitle(m.scope.rawValue)
      .searchable(text: $m.search, prompt: "Name or host")
      .toolbar { controls }
    }
    .frame(minWidth: 880, minHeight: 540)
    .modifier(Interactions(m: m))
  }
}
extension Manager {
  func toggleHold() {
    var p = policy
    p.hold.toggle()
    configure(p)
  }
}
extension MainView {
  @ToolbarContentBuilder var controls: some ToolbarContent {
    ToolbarItemGroup {
      Button {
        m.openDownloads()
      } label: {
        Label("Add links", systemImage: "plus")
      }.keyboardShortcut("n").help("Add downloads")
      Button{m.panel = .repository}label:{Label("Model downloads",systemImage:"cube.transparent")}.help("Browse public Hugging Face models")
      Button {m.openDownloads(.media)} label:{Label("Media export",systemImage:"play.rectangle")}.help("Add downloads in Media mode (⇧⌘M)")
      Button {
        m.toggleHold()
      } label: {
        Label(
          m.policy.hold ? "Continue queue" : "Hold queue",
          systemImage: m.policy.hold ? "play.fill" : "pause.fill")
      }.help(m.policy.hold ? "Continue queue" : "Hold queue")
      Button {
        m.panel = .settings
      } label: {
        Label("Settings", systemImage: "slider.horizontal.3")
      }.help("Transfer settings")
      Button {
        m.inspector.toggle()
      } label: {
        Label("Details", systemImage: "sidebar.right")
      }.help("Toggle details")
    }
  }
}
struct Interactions: ViewModifier {
  @ObservedObject var m: Manager
  func body(content: Content) -> some View {
    content
      .sheet(item: $m.panel) { panel in
        switch panel {
        case .add: AddPanel(m: m, session: m.media)
        case .repository: RepositoryPanel(m:m)
        case .settings: Preferences(m: m, p: m.policy)
        }
      }
      .alert("Update available", isPresented: Binding(get:{m.availableRelease != nil},set:{if !$0 {m.availableRelease=nil}}), presenting:m.availableRelease) { offer in
        Button("Download…"){m.downloadUpdate(offer)}.disabled(!m.ready)
        Button("Later",role:.cancel){}
      } message: { offer in
        Text("UDM \(offer.version) is available. The release digest has a valid project signature. Apple notarization is separate.")
      }
      .alert(
        "Download Manager",
        isPresented: Binding(get: { !m.error.isEmpty }, set: { if !$0 { m.error = "" } })
      ) {
        Button("OK") { m.error = "" }
      } message: {
        Text(m.error)
      }
      .alert(
        m.removal?.complete == true ? "Remove from history?" : "Discard download?",
        isPresented: Binding(get: { m.removal != nil }, set: { if !$0 { m.removal = nil } }),
        presenting: m.removal
      ) { job in
        Button("Remove", role: .destructive) { m.action("remove", job) }
        Button("Cancel", role: .cancel) {}
      } message: { job in
        Text(
          job.complete
            ? "The saved file will stay in its folder."
            : "This also deletes the unfinished partial file.")
      }
      .onOpenURL { m.handle($0) }
      .dropDestination(for: URL.self) { values, _ in
        let links = values.filter { ["http", "https"].contains($0.scheme ?? "") }
        guard !links.isEmpty else { return false }
        m.add(links.map(\.absoluteString).joined(separator: "\n"))
        return true
      }
      .onChange(of: m.scope) { _, _ in m.selected = nil }
  }
}
final class Delegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    Manager.shared.start()
    // Normalize shifted key equivalents within the library window.
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      guard event.modifierFlags.intersection([.command, .shift, .option, .control]) == [.command, .shift],
        event.charactersIgnoringModifiers?.lowercased() == "m",
        let window = event.window, window.canBecomeMain,
        window.attachedSheet == nil, Manager.shared.panel == nil
      else { return event }
      Manager.shared.openDownloads(.media)
      return nil
    }
    #if SMOKE
      startSmokeTest()
    #endif
    NSApp.activate(ignoringOtherApps: true)
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    Manager.shared.stop()
  }
}
@main struct UDMApp: App {
  @NSApplicationDelegateAdaptor(Delegate.self) var delegate
  @StateObject var m = Manager.shared
  var body: some Scene {
    Window("Universal Download Manager", id: "library") { MainView(m: m) }
      .defaultSize(width: 1040, height: 660)
      .commands {
        CommandMenu("Transfers") {
          Button("Add Media…") { m.openDownloads(.media) }
            .keyboardShortcut("m", modifiers: [.command, .shift]).disabled(m.panel != nil)
          Divider()
          Button(m.policy.hold ? "Continue queue" : "Hold queue") { m.toggleHold() }
            .keyboardShortcut("p", modifiers:[.command,.shift]).disabled(!m.ready || m.panel != nil)
          Button("Show or hide details") { m.inspector.toggle() }
            .keyboardShortcut("i", modifiers:[.command,.option])
          Divider()
          Button("Pause selected download") { if let job=m.current {m.action("pause",job)} }
            .keyboardShortcut("p", modifiers:[.command,.option])
            .disabled(m.current?.canPause != true || m.panel != nil)
          Button("Resume selected download") { if let job=m.current {m.action("resume",job)} }
            .keyboardShortcut("r", modifiers:[.command,.option])
            .disabled(m.current?.canResume != true || m.panel != nil)
          Button("Show in Finder") { if let job=m.current {m.reveal(job)} }
            .keyboardShortcut("r").disabled(m.current?.complete != true)
          Button("Check file now") { if let job=m.current {m.inspector=true; m.verify(job)} }
            .keyboardShortcut("k", modifiers:[.command,.option]).disabled(m.current?.complete != true)
          Button("Move to front") { if let job=m.current {m.action("first",job)} }
            .disabled(m.current?.complete != false || m.panel != nil)
          Button("Replace link…") { if let job=m.current {m.replace(job)} }
            .disabled(m.current?.canResume != true || m.panel != nil)
          Button("Repair to a new copy…") { if let job=m.current {m.repair(job)} }
            .disabled(m.current?.complete != true || m.current?.expected.isEmpty != false || m.panel != nil)
          Button(m.current?.complete == true ? "Remove from history…" : "Discard download…") {m.removal=m.current}
            .disabled(m.current?.busy != false || m.panel != nil)
        }
        CommandGroup(after: .appInfo) {
          Button(m.checkingUpdates ? "Checking…" : "Check for Updates…") { m.checkUpdates(manual:true) }.disabled(m.checkingUpdates)
        }
        CommandGroup(replacing: .appSettings) {
          Button("Transfer Settings…") { m.panel = .settings }.keyboardShortcut(",")
        }
        CommandGroup(after: .pasteboard) {
          Button("Add Links from Clipboard") { m.paste() }.keyboardShortcut(
            "v", modifiers: [.command, .shift])
        }
      }
    MenuBarExtra("UDM", systemImage: "arrow.down.circle") { Tray(m: m) }
  }
}
struct Tray: View {
  @ObservedObject var m: Manager
  @Environment(\.openWindow) var openWindow
  func show() {
    openWindow(id: "library")
    NSApp.activate(ignoringOtherApps: true)
  }
  var body: some View {
    Text("\(m.jobs.filter(\.busy).count) active · \(bytes(m.speed))/s")
    ForEach(m.jobs.filter(\.busy).prefix(5)) { j in Text("\(j.name) · \(Int(j.fraction*100))%") }
    Divider()
    Button("Show Downloads") { show() }
    Button("Add Links…") {
      show()
      m.openDownloads()
    }
    Button(m.policy.hold ? "Continue Queue" : "Hold Queue") { m.toggleHold() }
    Divider()
    Button("Quit UDM") { NSApp.terminate(nil) }
  }
}
