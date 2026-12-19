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
      m.handle(
        URL(
          string: "udm://add?url=" + link.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics)!)!)
    case 1:
      precondition(m.panel == .add && m.input == link)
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
      capture("complete")
      timer.invalidate()
      NSApp.terminate(nil)
    default: break
    }
    phase += 1
  }
}
