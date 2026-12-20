import SwiftUI
import UserNotifications

typealias LocalState<T> = SwiftUI.State<T>
struct AddPanel: View {
  @ObservedObject var m: Manager
  @ObservedObject var session: MediaSession
  @LocalState var media = MediaRequest()
  @LocalState var advanced = false
  @LocalState var started = false
  @LocalState var autoAudio = false
  @LocalState var releaseLink = ""
  @Environment(\.dismiss) var dismiss
  @AppStorage("folder") var folder = FileManager.default.urls(
    for: .downloadsDirectory, in: .userDomainMask)[0].path
  @LocalState var assets = [Release.Asset]()
  @LocalState var releaseStatus = ""
  @LocalState var hash = ""
  @LocalState var name = ""
  @LocalState var organize=false
  @LocalState var planningError=""
  @LocalState var checkStatus=""
  @LocalState var checking=false
  @LocalState var suggestion=""
  var plan: LinkPlan { LinkPlan(m.input) }
  var urls: [String] { plan.links }
  func checkLink() {
    guard urls.count==1, let u=URL(string:urls[0]) else{return}
    let original=m.input
    checking=true; suggestion=""; checkStatus="Checking headers…"
    Task { @MainActor in
      defer{checking=false}
      do {
        let result=try await LinkCheck.inspect(u)
        guard m.input==original else{return}
        checkStatus=result.detail
        if let filename=result.name {suggestion=safeName(filename)}
      } catch {
        if m.input==original {checkStatus="Could not check this link. You can still try the download."}
      }
    }
  }
  var valid: Bool {
    !urls.isEmpty && (m.replacement==nil || urls.count==1) && urls.count <= 100 && Set(urls).count == urls.count
      && urls.allSatisfy {
        guard let u = URL(string: $0), ["http", "https"].contains(u.scheme?.lowercased() ?? ""),
          u.host != nil, u.user == nil, u.password == nil
        else { return false }
        return true
      }
      && (urls.count > 1 || hash.isEmpty
        || hash.range(of: "^[a-fA-F0-9]{64}$", options: .regularExpression) != nil)
  }
  var files: [URL] {
    var taken = Set(m.jobs.map { $0.path.lowercased() })
    let links=urls
    return links.prefix(100).map { link in
      let base =
        links.count == 1 && !name.isEmpty ? name : (URL(string: link)?.lastPathComponent ?? "")
      let parent = URL(fileURLWithPath:folder,isDirectory:true)
      let target = organize ? parent.appendingPathComponent(LinkPlan.category(base),isDirectory:true) : parent
      let url = unused(base, in: target, taken: taken)
      taken.insert(url.path.lowercased())
      return url
    }
  }
}
extension AddPanel {
  func choose() {
    let p = NSOpenPanel()
    p.canChooseDirectories = true
    p.canChooseFiles = false
    p.canCreateDirectories = true
    if p.runModal() == .OK, let url = p.url { folder = url.path }
  }
  func submit() {
    guard valid else { return }
    let paths = files
    if organize {
      do {try LinkPlan.prepare(Set(paths.map{$0.deletingLastPathComponent()}))}
      catch {planningError="Cannot use a category folder. Check permissions and symbolic links.";return}
    }
    for (i, link) in urls.enumerated() {
      m.send([
        "op": m.replacement==nil ? "add":"replace","id":m.replacement?.id ?? "", "url": link, "path": paths[i].path, "hash": paths.count == 1 ? hash : "",
      ])
    }
    m.scope = .all
    m.search = ""
    m.input = ""
    dismiss()
  }
  var destination: some View {
    HStack {
      Image(systemName: "folder.fill").foregroundStyle(.blue)
      Text(folder).lineLimit(1).truncationMode(.middle)
      Spacer()
      Button("Choose…") { choose() }
    }
  }
}
extension AddPanel {
  @ViewBuilder var fileOptions: some View {
      if urls.count == 1, let api = Release.endpoint(urls[0]) {
        HStack {
          Button("Find release files") {
            releaseStatus = "Looking up release…"
            Task { @MainActor in
              do {
                let result = try await Release.load(api)
                guard urls.count == 1, Release.endpoint(urls[0]) == api else { return }
                assets = result
                releaseStatus = assets.isEmpty ? "No downloadable assets found." : ""
              } catch { releaseStatus = "Public release unavailable. Try a direct link." }
            }
          }
          if !assets.isEmpty {
            Menu("Choose file") {
              ForEach(assets) { file in
                Button(file.name + " · " + bytes(file.size)) {
                  m.input = file.browser_download_url.absoluteString
                  releaseLink = m.input
                  name = file.name
                  hash = file.hash
                  advanced = !hash.isEmpty
                }
              }
            }
          }
          Text(releaseStatus).font(.caption)
        }.onChange(of: m.input) { _, _ in
          assets = []
          releaseStatus = ""
        }
      }
      if urls.count <= 1 {
        TextField(urls.first.flatMap { URL(string:$0)?.lastPathComponent }.flatMap { $0.isEmpty ? nil : $0 } ?? "File name (optional)", text: $name).textFieldStyle(.roundedBorder)
        DisclosureGroup("Advanced",isExpanded:$advanced) {
          TextField("Expected SHA-256 (optional)", text: $hash).textFieldStyle(.roundedBorder)
        }
      }
      if urls.count == 1 && valid {
        HStack {
          Button("Check size") {checkLink()}.disabled(checking)
            .help("Send a HEAD request without browser cookies. Avoid checking one-use links.")
          Text(checkStatus.isEmpty ? "Optional header request. Skip for one-use links." : checkStatus)
            .font(.caption).foregroundStyle(.secondary)
        }
        if !suggestion.isEmpty && suggestion != name {
          Button("Use server name: "+suggestion){name=suggestion}.lineLimit(1)
        }
      }
      HStack {
        Toggle("Sort into folders by file type",isOn:$organize)
        Spacer()
        if plan.repeats>0 { Text("Duplicates skipped: "+String(plan.repeats)).font(.caption) }
      }
      if !planningError.isEmpty{Text(planningError).foregroundStyle(.orange)}
      if !urls.isEmpty {
        if valid {
          ScrollView {
            VStack(alignment: .leading, spacing: 4) {
              ForEach(Array(zip(files,urls)),id: \.0) { file, link in
                HStack {
                  Label((organize ? file.deletingLastPathComponent().lastPathComponent + "/" : "") + file.lastPathComponent, systemImage:"doc").lineLimit(1).truncationMode(.middle)
                  Spacer()
                  Text(URL(string:link)?.host ?? "").font(.caption).lineLimit(1).truncationMode(.middle)
                }
              }
            }.frame(maxWidth: .infinity, alignment: .leading)
          }.frame(height: min(98, CGFloat(urls.count * 22))).foregroundStyle(.secondary)
        } else {
          Text(
            "Check the links and digest. Use up to 100 unique direct links without embedded credentials."
          ).foregroundStyle(.orange).font(.callout)
        }
      }
  }
}
extension AddPanel {
  var isMedia: Bool { m.mode.usesMedia(urls,replacing:m.replacement != nil) }
  var mediaRequest: MediaRequest {
    var copy=media
    copy.link=urls.first ?? ""
    return copy
  }
  var mixed: Bool {
    m.replacement == nil && m.mode == .auto && urls.count > 1 && urls.contains(where:DownloadMode.page)
  }
  var canSubmit: Bool {
    if isMedia {return !session.running && urls.count==1 && mediaRequest.valid}
    return valid && m.ready && !mixed && !(urls.count==1 && Release.endpoint(urls[0]) != nil)
  }
  var header: some View {
    VStack(alignment:.leading,spacing:10) {
      HStack {
        Text(m.replacement==nil ? "Add downloads":"Replace link").font(.title2.bold())
        Spacer()
        Button("Paste") {
          if let text=NSPasteboard.general.string(forType:.string) {m.input=text}
        }
      }
      if let old=m.replacement {
        Text("Original kept · "+bytes(old.saved)+" saved. A trusted SHA-256 can let UDM reuse intact ranges.")
          .font(.callout).onAppear{hash=old.expected;name=old.name;advanced = !hash.isEmpty}
      }
      ZStack(alignment:.topLeading) {
        TextEditor(text:$m.input).font(.system(.body,design:.monospaced))
          .scrollContentBackground(.hidden).padding(6)
        if m.input.isEmpty {
          Text("Paste a file or video link, or add one file URL per line")
            .foregroundStyle(.secondary).padding(.horizontal,11).padding(.vertical,7).allowsHitTesting(false)
        }
      }.frame(height:66).background(Color(nsColor:.textBackgroundColor),in:RoundedRectangle(cornerRadius:8))
        .overlay(RoundedRectangle(cornerRadius:8).stroke(.quaternary))
      if m.replacement==nil {
        HStack {
          Picker("Download type",selection:$m.mode) {
            ForEach(DownloadMode.allCases,id:\.self) {Text($0.rawValue).tag($0)}
          }.labelsHidden().pickerStyle(.segmented).frame(width:228)
          Spacer()
          if !urls.isEmpty {
            Label(isMedia ? "Media export" : urls.count>1 ? "\(urls.count) links" : "File download",
                  systemImage:isMedia ? "play.rectangle" : "doc")
             .font(.callout).foregroundStyle(.secondary)
          }
        }
      }
    }
  }
  @ViewBuilder var options: some View {
    if m.mode == .media && urls.count>1 {
      Text("Export one media link at a time. For a playlist, paste its URL and enable Include playlist.")
        .foregroundStyle(.orange)
    } else if mixed {
      Text("This batch includes a media page or stream. Export it separately, or choose File to save the original responses.")
        .foregroundStyle(.orange)
    } else if isMedia {
      MediaOptions(request:$media).disabled(session.running)
      Text("Use media you have permission to save. Exports run outside the queue. Keep UDM open.")
        .font(.caption).foregroundStyle(.secondary)
    } else {
      fileOptions
    }
  }
  @ViewBuilder var actions: some View {
    if session.running || started {
      HStack {
        if session.running {ProgressView().controlSize(.small)}
        Text(session.progress).font(.callout).lineLimit(2).textSelection(.enabled)
        Spacer()
        if !session.results.isEmpty {
          Button("Show in Finder") {NSWorkspace.shared.activateFileViewerSelecting(session.results)}
        }
        if session.running {Button("Stop export") {session.cancel()}}
      }
    }
    HStack {
      Text("Existing files are kept.").font(.caption).foregroundStyle(.secondary)
      Spacer()
      Button(session.running ? "Hide" : started ? "Close" : "Cancel") {
        m.input=""
        dismiss()
      }.keyboardShortcut(.cancelAction)
      if !(session.running && isMedia) {
        Button(isMedia ? "Export \(media.format.rawValue)" : urls.count>1 ? "Add \(urls.count) downloads" : "Download") {
          guard canSubmit else{return}
          if isMedia {
            session.request=mediaRequest
            started=true
            session.begin(URL(fileURLWithPath:folder,isDirectory:true))
          } else {submit()}
        }.keyboardShortcut(.defaultAction).disabled(!canSubmit)
      }
    }
  }
  var body:some View {
    VStack(alignment:.leading,spacing:13) {
      header
      options
      destination.disabled(session.running && isMedia)
      Divider()
      actions
    }.padding(22).frame(width:570)
      .onAppear {
        if session.running && isMedia {media=session.request;started=true}
      }
      .onChange(of:m.input,initial:true) {old,new in
        if old != new && m.replacement == nil && new != releaseLink {
          name="";hash="";releaseLink=""
        }
        if !session.running {
          let audio = urls.count==1 && DownloadMode.audio(urls[0])
          if audio && media.format == .mp4 {media.format = .m4a;autoAudio=true}
          if !audio && autoAudio {
            if media.format == .m4a {media.format = .mp4}
            autoAudio=false
          }
        }
        suggestion="";checkStatus="";planningError="";assets=[];releaseStatus=""
        if !session.running {started=false}
      }
  }
}
struct Preferences: View {
  @ObservedObject var m: Manager
  @LocalState var p: Policy
  @LocalState var connector=""
  @LocalState var confirmingKey=false
  @Environment(\.dismiss) var dismiss
  @AppStorage("prefillLinks") var prefillLinks = true
  @AppStorage("avoidMetered") var avoidMetered = false
  @AppStorage("releaseChecks") var releaseChecks = false
  @AppStorage("notify") var notify = false
  var body: some View {
    VStack(alignment: .leading) {
      Text("Transfer settings").font(.title2.bold())
      Form {
        Section("Browser connector"){
          HStack{
            Button("Enable"){do{try BrowserSetup.install(true);connector="Connector enabled. Load the extension in your browser."}catch{connector=error.localizedDescription}}
            Button("Remove"){do{try BrowserSetup.install(false);connector="Connector removed for this installation."}catch{connector=error.localizedDescription}}
          }
          Text(connector.isEmpty ? "Optional native link review for Chrome, Chromium, Brave, Edge and Firefox." : connector).font(.caption)
        }
        Section("Privacy"){
          Toggle("Fill Add downloads with copied links when opened",isOn:$prefillLinks)
          Toggle("Check GitHub for updates on launch, including betas",isOn:$releaseChecks)
          if m.keychain{Label("Source key stored in Keychain", systemImage:"lock.fill")}
          else{Button("Move source key to Keychain…"){confirmingKey=true}
            .alert("Move the local key to this Mac’s Keychain?",isPresented:$confirmingKey){
              Button("Move key"){m.send(["op":"secure"]);dismiss()}
              Button("Cancel",role:.cancel){}
            } message:{Text("You will need this Keychain to reopen the queue. macOS may ask for access after an app update.")}
          }
        }
        Section("Queue") {
          Stepper("Concurrent files: \(p.slots)", value: $p.slots, in: 1...8)
          Stepper("Requests per file: \(p.streams)", value: $p.streams, in: 1...8)
          Text("Set to 1 for new one-use links. Single streams restart from zero.").font(.caption)
            .foregroundStyle(
              .secondary)
          Picker("Combined speed limit", selection: $p.limit) {
            ForEach(
              [
                0, 250000, 500000, 1_000_000, 2_000_000, 5_000_000, 10_000_000, 20_000_000,
                50_000_000,
              ], id: \.self
            ) { n in Text(n == 0 ? "Unlimited" : bytes(n) + "/s").tag(n) }
          }
        }
        Section("Schedule") {
          Picker("Start", selection: $p.start) {
            ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
          }
          Picker("Stop", selection: $p.end) {
            ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
          }
          Text(
            p.start == p.end
              ? "Matching hours allow downloads all day."
              : "Local time. UDM must be running and the Mac awake."
          ).font(.caption).foregroundStyle(.secondary)
        }
        Toggle("Pause on expensive networks and Low Data Mode", isOn: $avoidMetered).onChange(
          of: avoidMetered
        ) { _, _ in m.updateNetwork() }
        Toggle("Notify when files finish", isOn: $notify).onChange(of: notify) { _, enabled in
          if enabled {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) {
              _, _ in
            }
          }
        }
      }.formStyle(.grouped)
      HStack {
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Save") {
          m.configure(p)
          dismiss()
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(20).frame(width: 470, height: 610)
  }
}
