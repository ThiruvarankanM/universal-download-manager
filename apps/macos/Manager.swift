import Network
import SwiftUI
import UserNotifications

enum Panel: String, Identifiable {
  case add, settings, repository
  var id: String { rawValue }
}
final class Manager: ObservableObject {
  static let shared = Manager()
  let media=MediaSession()
  @Published var checkingUpdates = false
  @Published var availableRelease: ReleaseFeed?
  @Published var checking = Set<String>()
  @Published var results = [String:String]()
  @Published var jobs = [Download]()
  @Published var policy = Policy()
  @Published var allowed = true
  @Published var panel: Panel?
  @Published var selected: String?
  @Published var search = ""
  @Published var scope = Scope.all
  @Published var error = ""
  @Published var replacement:Download?
  @Published var input = ""
  @Published var mode = DownloadMode.auto
  @Published var history = Array(repeating: 0, count: 50)
  @Published var ready = false
  @Published var keychain = false
  @Published var networkHold = false
  private let monitor = NWPathMonitor()
  func applyNetwork(_ path: NWPath) {
    let enabled = UserDefaults.standard.bool(forKey: "avoidMetered")
    networkHold = enabled && (path.isConstrained || path.isExpensive)
    send(["op": "network", "hold": networkHold])
  }
  func updateNetwork() { applyNetwork(monitor.currentPath) }
  @Published var inspector = true
  @Published var removal: Download?
  #if SMOKE
    let profile = URL(fileURLWithPath: ProcessInfo.processInfo.environment["UDM_TEST_DIR"]!)
  #else
    let profile = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[
      0
    ]
    .appendingPathComponent("Universal Download Manager")
  #endif
  let process = Process()
  let commands = Pipe()
  private let writer = DispatchQueue(label: "udm.writer")
  var quitting = false
  var current: Download? { jobs.first { $0.id == selected } }
  var speed: Int { jobs.reduce(0) { $0 + $1.speed } }
  var filtered: [Download] {
    jobs.filter {
      scope.accepts($0)
        && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
          || $0.host.localizedCaseInsensitiveContains(search))
    }
  }
}
extension Manager {
  func start() {
    #if !SMOKE
      let defaults = UserDefaults.standard
      if defaults.bool(forKey:"releaseChecks") && Date().timeIntervalSince1970 - defaults.double(forKey:"lastReleaseCheck") > 86400 {
        checkUpdates(manual:false)
      }
    #endif
    let output = Pipe()
    process.standardOutput = output
    process.standardInput = commands
    process.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/udm")
    process.arguments = ["serve", profile.path]
    if UserDefaults.standard.bool(forKey: "avoidMetered") {
      var env = ProcessInfo.processInfo.environment
      env["UDM_WAIT_FOR_NETWORK"] = "1"
      process.environment = env
    }
    process.terminationHandler = { [weak self] _ in
      DispatchQueue.main.async {
        guard let self else { return }
        self.ready = false
        if self.quitting {
          NSApp.reply(toApplicationShouldTerminate: true)
        } else {
          self.error =
            "Download service stopped. Quit and reopen UDM. Check that another copy is not running."
        }
      }
    }
    do { try process.run() } catch {
      self.error = error.localizedDescription
      return
    }
    monitor.pathUpdateHandler = { [weak self] path in
      DispatchQueue.main.async { self?.applyNetwork(path) }
    }
    monitor.start(queue: DispatchQueue(label: "udm.network"))
    DispatchQueue.global(qos: .userInitiated).async {
      var buffer = Data()
      while true {
        let chunk = output.fileHandleForReading.availableData
        if chunk.isEmpty { break }
        buffer.append(chunk)
        while let index = buffer.firstIndex(of: 10) {
          let data = buffer.prefix(upTo: index)
          buffer.removeSubrange(...index)
          if let snap = try? JSONDecoder().decode(Snapshot.self, from: data) {
            DispatchQueue.main.async { self.receive(snap) }
          } else if let message = try? JSONDecoder().decode([String: String].self, from: data)[
            "error"]
          {
            DispatchQueue.main.async { self.error = message }
          }
        }
      }
    }
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      guard let self else { return }
      self.history = Array(self.history.dropFirst()) + [self.speed]
    }
  }
}
extension Manager {
  func receive(_ snap: Snapshot) {
    if ready {
      let previous = Set(jobs.filter { !$0.complete }.map(\.id))
      for job in snap.jobs where job.complete && previous.contains(job.id) {
        if UserDefaults.standard.bool(forKey: "notify") {
          let content = UNMutableNotificationContent()
          content.title = job.label
          content.body = job.name
          UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: job.id, content: content, trigger: nil))
        }
      }
    }
    jobs = snap.jobs
    policy = snap.policy
    allowed = snap.allowed
    keychain = snap.keychain
    ready = true
    let n = jobs.filter(\.busy).count
    NSApp.dockTile.badgeLabel = n > 0 ? String(n) : nil
  }
}
extension Manager {
  func send(_ value: [String: Any]) {
    guard process.isRunning, let data = try? JSONSerialization.data(withJSONObject: value) else {
      return
    }
    writer.async {
      do { try self.commands.fileHandleForWriting.write(contentsOf: data + Data([10])) } catch {
        DispatchQueue.main.async { self.error = "Download engine unavailable." }
      }
    }
  }
  func action(_ op: String, _ job: Download) { send(["op": op, "id": job.id]) }
  func configure(_ policy: Policy) {
    if let data = try? JSONEncoder().encode(policy),
      let p = try? JSONSerialization.jsonObject(with: data)
    {
      send(["op": "policy", "policy": p])
    }
  }
  func stop() -> NSApplication.TerminateReply {
    guard process.isRunning else { return .terminateNow }
    if media.running{media.cancel()}
    quitting = true
    send(["op": "quit"])
    return .terminateLater
  }
}
extension Manager {
  func replace(_ job:Download){
    guard panel == nil else{return}
    mode = .file;replacement=job;input="";panel = .add
  }
  func openDownloads(_ initial: DownloadMode = .auto) {
    guard panel == nil else {return}
    if initial == .media && media.running {
      add(media.request.link, mode: .media)
      return
    }
    guard UserDefaults.standard.object(forKey:"prefillLinks") as? Bool != false else {
      add("", mode:initial)
      return
    }
    let board = NSPasteboard.general
    let hidden = ["org.nspasteboard.ConcealedType","org.nspasteboard.TransientType"]
      .contains { board.types?.contains(NSPasteboard.PasteboardType($0)) == true }
    let text = hidden ? "" : DownloadMode.clipboard(board.string(forType: .string))
    add(text, mode: initial)
  }
  func add(_ value: String, mode initial: DownloadMode = .auto) {
    if replacement != nil && panel == .add{return}
    replacement=nil
    if panel == .add && !input.isEmpty && !value.isEmpty {
      input += "\n" + value
      mode = .auto
    } else {
      mode = initial
      input = value
    }
    panel = .add
  }
  func paste() {
    let text = DownloadMode.clipboard(NSPasteboard.general.string(forType: .string))
    if !text.isEmpty || panel == nil {add(text)}
  }
  private static var seen=[UUID]()
  func handle(_ link: URL) {
    guard link.scheme == "udm", ["add","media"].contains(link.host ?? ""),
          link.absoluteString.utf8.count <= 80000,
          let items = URLComponents(url:link,resolvingAgainstBaseURL:false)?.queryItems else {return}
    let links = items.filter { $0.name == "url" }.map { $0.value ?? "" }
    guard BrowserRequest.valid(links, media:link.host=="media") else { return }
    if panel != nil && (panel != .add || replacement != nil || link.host=="media") {
      error="Finish the open dialog, then send the link again."
      return
    }
    let value = links.joined(separator:"\n")
    if let id=items.first(where:{$0.name=="request"})?.value.flatMap(UUID.init(uuidString:)){
      if Self.seen.contains(id){return}
      Self.seen=Array((Self.seen+[id]).suffix(128))
    }
    if link.host=="media"{
      guard !media.running else{error="A media export is already running.";return}
      add(value, mode: .media)
    }else{add(value)}
    NSApp.activate(ignoringOtherApps: true)
  }
  func reveal(_ job: Download) { NSWorkspace.shared.activateFileViewerSelecting([job.file]) }
}
