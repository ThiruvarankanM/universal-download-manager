import SwiftUI

extension Manager {
  func checkUpdates(manual:Bool) {
    guard !checkingUpdates else {return}
    checkingUpdates = true
    let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    Task { @MainActor in
      defer { checkingUpdates = false }
      do {
        let offer = try await ReleaseFeed.latest(after:current)
        UserDefaults.standard.set(Date().timeIntervalSince1970,forKey:"lastReleaseCheck")
        if let offer {
          availableRelease = offer
        } else if manual {
          error = "UDM \(current) is up to date."
        }
      } catch {
        if manual {self.error = "Could not verify a newer release. Check your connection and try again later."}
      }
    }
  }
  func downloadUpdate(_ offer:ReleaseFeed) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "UDM-\(offer.version)-macOS-arm64.dmg"
    panel.message = "UDM will verify the disk image against the signed release digest. Open it in Finder to install."
    guard panel.runModal() == .OK,let path = panel.url?.path else {return}
    send(["op":"add","url":ReleaseFeed.asset(offer.version,ReleaseFeed.filename).absoluteString,
      "hash":offer.sha256,"path":path])
  }
}
