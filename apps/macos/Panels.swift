import SwiftUI
import UserNotifications

typealias LocalState<T> = SwiftUI.State<T>
struct AddPanel: View {
  @ObservedObject var m: Manager
  @Environment(\.dismiss) var dismiss
  @AppStorage("folder") var folder = FileManager.default.urls(
    for: .downloadsDirectory, in: .userDomainMask)[0].path
  @LocalState var assets = [Release.Asset]()
  @LocalState var releaseStatus = ""
  @LocalState var hash = ""
  @LocalState var name = ""
  var urls: [String] { m.input.split(whereSeparator: { $0.isWhitespace }).map(String.init) }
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
    return urls.prefix(100).map { link in
      let base =
        urls.count == 1 && !name.isEmpty ? name : (URL(string: link)?.lastPathComponent ?? "")
      let url = unused(base, in: URL(fileURLWithPath: folder), taken: taken)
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
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text(m.replacement==nil ? "Add downloads":"Replace link").font(.title2.bold())
        Spacer()
        Button("Paste") { m.input = NSPasteboard.general.string(forType: .string) ?? "" }
      }
      if let old=m.replacement{
        Text("Original kept · "+bytes(old.saved)+" saved. With a trusted SHA-256 and a compatible server, UDM can reuse intact ranges. Otherwise it starts separately.").font(.callout)
          .onAppear{hash=old.expected;name=old.name}
      }
      Text("HTTP or HTTPS links · One per line").foregroundStyle(.secondary)
      TextEditor(text: $m.input).font(.system(.body, design: .monospaced)).frame(height: 85)
        .padding(6).background(
          Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8)
        ).overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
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
                  name = file.name
                  hash = file.hash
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
        TextField("File name (optional)", text: $name).textFieldStyle(.roundedBorder)
        TextField("Expected SHA-256 (optional)", text: $hash).textFieldStyle(.roundedBorder)
      }
      destination
      if !urls.isEmpty {
        if valid {
          ScrollView {
            VStack(alignment: .leading, spacing: 4) {
              ForEach(files, id: \.self) { url in
                Label(url.lastPathComponent, systemImage: "doc").lineLimit(1)
              }
            }.frame(maxWidth: .infinity, alignment: .leading)
          }.frame(height: min(98, CGFloat(urls.count * 22))).foregroundStyle(.secondary)
        } else {
          Text(
            "Check the links and digest. Use up to 100 unique direct links without embedded credentials."
          ).foregroundStyle(.orange).font(.callout)
        }
      }
      Divider()
      HStack {
        Text("Existing files are kept.").font(.caption).foregroundStyle(.secondary)
        Spacer()
        Button("Cancel") {
          m.input = ""
          dismiss()
        }.keyboardShortcut(.cancelAction)
        Button(urls.count > 1 ? "Add \(urls.count) downloads" : "Download") { submit() }
          .keyboardShortcut(.defaultAction).disabled(
            !valid || !m.ready || (urls.count == 1 && Release.endpoint(urls[0]) != nil))
      }
    }.padding(24).frame(width: 530)
  }
}
struct Preferences: View {
  @ObservedObject var m: Manager
  @LocalState var p: Policy
  @LocalState var connector=""
  @LocalState var confirmingKey=false
  @Environment(\.dismiss) var dismiss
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
