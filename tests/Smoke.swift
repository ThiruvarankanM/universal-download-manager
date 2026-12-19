import SwiftUI

func startSmokeTest() {
  let m = Manager.shared
  var phase = 0
  let link = ProcessInfo.processInfo.environment["UDM_TEST_URL"]!
  func capture(_ name: String) {
    guard
      let view = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 800 })?.contentView
    else { fatalError("Window not visible") }
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
      fatalError("Missing view")
    }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try! bitmap.representation(using: .png, properties: [:])!.write(
      to: m.profile.appendingPathComponent(name + ".png"))
  }
  Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { timer in
    guard m.error.isEmpty else { fatalError(m.error) }
    guard m.ready else { return }
    guard NSApp.windows.contains(where: { $0.isVisible && $0.frame.width > 800 }) else { return }
    switch phase {
    case 0:
      capture("empty")
      if ProcessInfo.processInfo.environment["UDM_BROWSER_TEST"] == "1" { break }
      let host = Process()
      host.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/udm-browser")
      host.arguments = ["chrome-extension://gmdbaifeaaiecjapifhmgcjimfdenlci/"]
      let input = Pipe()
      host.standardInput = input
      host.standardOutput = FileHandle.nullDevice
      let request = UUID().uuidString
      let message = try! JSONSerialization.data(withJSONObject:["version":1,"url":link,"media":false,"request":request])
      var length = UInt32(message.count).littleEndian
      try! host.run()
      try! input.fileHandleForWriting.write(contentsOf:Data(bytes:&length,count:4)+message)
      try! input.fileHandleForWriting.close()
    case 1:
      guard m.panel == .add else {return}
      if ProcessInfo.processInfo.environment["UDM_BATCH_TEST"] == "1" {
        precondition(m.input == link+"\n"+link+"?a=b&c=d")
        m.input=link
      } else {precondition(m.input == link)}
      m.panel = nil
      m.send([
        "op": "add", "url": m.input, "path": m.profile.appendingPathComponent("Example.zip").path,
      ])
    case 2:
      guard let job = m.jobs.first else { return }
      if job.state == "failed" { fatalError(job.note) }
      guard job.complete else { return }
      m.selected = job.id
    case 3:
      m.verify(m.jobs[0])
    case 4:
      guard !m.checking.contains(m.jobs[0].id) else {return}
      precondition(m.results[m.jobs[0].id]?.hasPrefix("Matches") == true)
      capture("complete")
      timer.invalidate()
      NSApp.terminate(nil)
    default: break
    }
    phase += 1
  }
}
