import SwiftUI

struct RepositoryPanel: View {
  @ObservedObject var m: Manager
  @Environment(\.dismiss) var dismiss
  @LocalState var model = ""
  @LocalState var snapshot: ModelSnapshot?
  @LocalState var selected = Set<String>()
  @LocalState var message = ""
  @LocalState var loading = false
  @LocalState var filter = ""
  var entries: [ModelSnapshot.Asset] { snapshot?.siblings.filter { $0.safe } ?? [] }
  var picked: [ModelSnapshot.Asset] { entries.filter { selected.contains($0.id) } }
  var size: Int { picked.reduce(0) { $0 + min($1.size ?? 0, 1 << 50) } }
  func queue() {
    guard let snapshot else { return }
    let p = NSOpenPanel()
    p.canChooseDirectories = true
    p.canChooseFiles = false
    p.canCreateDirectories = true
    guard p.runModal() == .OK, let folder = p.url else { return }
    do {
      let space = try folder.resourceValues(forKeys: [.volumeAvailableCapacityKey])
        .volumeAvailableCapacity
      if let space, space < size {
        message = "Not enough space in this folder."
        return
      }
      let root = folder.appendingPathComponent(
        model.replacingOccurrences(of: "/", with: "-") + "-" + String(snapshot.sha.prefix(8)) + "-"
          + String(UUID().uuidString.prefix(6)))
      let files = picked.map { root.appendingPathComponent($0.id) }
      guard Set(files.map { $0.path.lowercased() }).count == files.count else {
        message = "Some filenames differ only by case."
        return
      }
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
      for file in files {
        try FileManager.default.createDirectory(
          at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      }
      for (item, file) in zip(picked, files) {
        m.send([
          "op": "add", "url": snapshot.link(model, item).absoluteString, "path": file.path,
          "hash": item.lfs?.sha256 ?? "",
        ])
      }
      m.scope = .all
      m.search = ""
      dismiss()
    } catch { message = error.localizedDescription }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label("Hugging Face models", systemImage: "cube.transparent").font(.title2.bold())
      Text(
        "Choose files from a public model. UDM saves them in a new folder pinned to the displayed revision."
      ).foregroundStyle(.secondary)
      HStack {
        TextField("Organization/model or model name", text: $model).textFieldStyle(.roundedBorder)
          .disabled(loading)
          .onChange(of: model) { _, _ in
            snapshot = nil
            selected = []
            message = ""
          }
        Button(loading ? "Finding…" : "Find files") {
          loading = true
          selected = []
          snapshot = nil
          message = ""
          Task { @MainActor in
            defer { loading = false }
            do { snapshot = try await ModelSnapshot.load(model) } catch {
              message = "Could not read a public model. Check the model ID."
            }
          }
        }.disabled(loading || !ModelSnapshot.valid(model))
      }
      if let snapshot {
        HStack {
          Text("Revision " + String(snapshot.sha.prefix(12))).font(.caption.monospaced())
          Spacer()
          Button("Select visible") {
            selected = Set(
              entries.filter { filter.isEmpty || $0.id.localizedCaseInsensitiveContains(filter) }
                .prefix(100).map(\.id))
          }
          Button("Clear") { selected = [] }
        }
        TextField("Filter by name or variant", text: $filter).textFieldStyle(.roundedBorder)
        List(entries.filter { filter.isEmpty || $0.id.localizedCaseInsensitiveContains(filter) }) {
          item in
          Toggle(
            isOn: Binding(
              get: { selected.contains(item.id) },
              set: { value in
                if value { selected.insert(item.id) } else { selected.remove(item.id) }
              })
          ) {
            HStack {
              Text(item.id).lineLimit(1).truncationMode(.middle)
              Spacer()
              Text(item.size.map(bytes) ?? "Unknown size").foregroundStyle(.secondary)
            }
          }.disabled(selected.count >= 100 && !selected.contains(item.id))
        }.frame(height: 235)
      }
      if !message.isEmpty { Text(message).foregroundStyle(.orange) }
      HStack {
        Text(
          "\(selected.count) files · " + bytes(size)
            + (picked.contains { $0.size == nil } ? " + unknown sizes" : ""))
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Choose folder…") { queue() }.disabled(selected.isEmpty || !m.ready).buttonStyle(
          .borderedProminent)
      }
    }.padding(24).frame(width: 600)
  }
}
