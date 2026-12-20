import SwiftUI

struct Sparkline: View {
  let samples: [Int]
  var body: some View {
    Canvas { ctx, size in
      let top = Double(max(1, samples.max() ?? 1))
      var line = Path()
      for (i, n) in samples.enumerated() {
        let p = CGPoint(
          x: size.width * CGFloat(i) / CGFloat(samples.count - 1),
          y: size.height - 2 - (size.height - 4) * Double(n) / top)
        if i == 0 { line.move(to: p) } else { line.addLine(to: p) }
      }
      var fill = line
      fill.addLine(to: CGPoint(x: size.width, y: size.height))
      fill.addLine(to: CGPoint(x: 0, y: size.height))
      fill.closeSubpath()
      ctx.fill(
        fill,
        with: .linearGradient(
          Gradient(colors: [.cyan.opacity(0.34), .blue.opacity(0.01)]), startPoint: .zero,
          endPoint: CGPoint(x: 0, y: size.height)))
      ctx.stroke(line, with: .color(.blue), lineWidth: 1.75)
    }.accessibilityLabel("Transfer speed over the last 50 seconds")
  }
}
struct Library: View {
  @ObservedObject var m: Manager
  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 10) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 42, height: 42)
        VStack(alignment: .leading) {
          Text("UDM").font(.system(size: 19, weight: .bold, design: .rounded))
          Text("Download Manager").font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
      }.padding(.leading, 12)
      List(selection: $m.scope) {
        Section("Library") {
          ForEach(Scope.allCases) { s in
            Label(s.rawValue, systemImage: s.icon).badge(m.jobs.filter(s.accepts).count).tag(s)
          }
        }
      }.listStyle(.sidebar)
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Label("Speed", systemImage: "arrow.down")
          Spacer()
          Text(bytes(m.speed) + "/s").monospacedDigit().bold()
        }.font(.caption)
        Sparkline(samples: m.history).frame(height: 45)
        Divider()
        Button {
          m.panel = .settings
        } label: {
          HStack {
            Image(systemName: "slider.horizontal.3")
            Text(m.policy.limit > 0 ? bytes(m.policy.limit) + "/s limit" : "No speed limit")
            Spacer()
            Image(systemName: "chevron.right")
          }
        }.buttonStyle(.plain).foregroundStyle(.secondary).font(.caption)
      }.padding(14)
    }.padding(.top, 10).navigationSplitViewColumnWidth(min: 185, ideal: 205, max: 260)
  }
}
struct TransferRow: View {
  @ObservedObject var m: Manager
  let job: Download
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: job.symbol).font(.system(size: 21, weight: .medium)).foregroundStyle(
        job.tint
      ).accessibilityHidden(true).frame(width: 42, height: 46).background(
        job.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text(job.name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
          Spacer()
          Text(job.label).font(.caption.weight(.medium)).foregroundStyle(job.tint)
        }
        if !job.complete {
          if job.total != nil {
            ProgressView(value: job.fraction).progressViewStyle(.linear).tint(job.tint)
              .accessibilityLabel("Transfer progress")
              .accessibilityValue(job.progress)
          } else if job.busy {
            ProgressView().progressViewStyle(.linear).tint(job.tint)
              .accessibilityLabel("Downloading, file size unknown")
          }
        }
        HStack {
          Text(job.host).lineLimit(1)
          Text("·")
          Text(job.complete ? bytes(job.done) : job.progress)
          Spacer()
          if job.speed > 0 {
            Text(bytes(job.speed) + "/s").foregroundStyle(.primary)
            Text(job.remaining)
          }
        }.font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
      }
      Group {
        if job.complete {
          Button {
            m.reveal(job)
          } label: {
            Image(systemName: "folder")
          }.accessibilityLabel("Show in Finder").accessibilityHint(job.name).help("Show in Finder")
        } else if job.canPause {
          Button {
            m.action("pause", job)
          } label: {
            Image(systemName: "pause.fill")
          }.accessibilityLabel("Pause").accessibilityHint(job.name).help("Pause")
        } else if job.canResume {
          Button {
            m.action("resume", job)
          } label: {
            Image(systemName: "play.fill")
          }.accessibilityLabel("Resume").accessibilityHint(job.name).help("Resume")
        } else {
          ProgressView().controlSize(.small)
        }
      }.buttonStyle(.borderless).frame(width: 24)
    }.padding(.vertical, 9).padding(.horizontal, 6).contentShape(Rectangle())
  }
}
struct Actions: View {
  @ObservedObject var m: Manager
  let j: Download
  var body: some View {
    if j.canPause { Button("Pause") { m.action("pause", j) } }
    if j.canResume { Button("Resume") { m.action("resume", j) } }
    if !j.complete { Button("Move to front") { m.action("first", j) } }
    if j.complete { Button("Show in Finder") { m.reveal(j) } }
    if !j.digest.isEmpty {
      Button("Copy SHA-256") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(j.digest, forType: .string)
      }
    }
    if j.canResume { Button("Replace link…") { m.replace(j) } }
    Divider()
    Button(j.complete ? "Remove from history" : "Discard download…", role: .destructive) {
      m.removal = j
    }.disabled(j.busy)
  }
}
struct Inspector: View {
  @ObservedObject var m: Manager
  let j: Download
  func field(_ name: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(name).foregroundStyle(.secondary).font(.caption)
      Text(value).textSelection(.enabled).font(.callout).fixedSize(
        horizontal: false, vertical: true)
    }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 17) {
        HStack {
          Text("Details").font(.headline)
          Spacer()
          Button {
            m.inspector = false
          } label: {
            Image(systemName: "xmark")
          }.buttonStyle(.plain).accessibilityLabel("Hide details")
        }
        Divider()
        Text(j.name).font(.title3.bold()).textSelection(.enabled)
        field("Source", j.host)
        if !j.protocol.isEmpty{field("Transport",j.protocol)}
        if !j.complete {
            field("Checkpointed",bytes(j.saved))
            if j.active>0{field("Active range requests",String(j.active))}
        }
        field("Location", j.file.deletingLastPathComponent().path)
        field("Status", j.note.isEmpty ? j.label : j.note)
        if !j.complete {
          field(
            "Resume",
            j.partial
              ? "Saved ranges will be checked on restart." : "May restart from the beginning.")
          Menu(j.cap > 0 ? bytes(j.cap) + "/s" : "Set file speed limit") {
            ForEach([0, 250000, 500000, 1_000_000, 2_000_000, 5_000_000, 10_000_000], id: \.self) {
              cap in
              Button(cap == 0 ? "Unlimited" : bytes(cap) + "/s") {
                m.send(["op": "cap", "id": j.id, "cap": cap])
              }
            }
          }
        }
        if !j.digest.isEmpty {
          field("SHA-256", j.digest)
          Text(
            j.expected.isEmpty
              ? "Calculated locally. No expected digest supplied."
              : j.expected == j.digest
                ? "Matched at download time." : "Does not match the expected digest."
          ).font(.caption).foregroundStyle(.secondary)
        }
        if j.complete && !j.digest.isEmpty {
          Button(m.checking.contains(j.id) ? "Checking…" : "Check file now") { m.verify(j) }
            .disabled(m.checking.contains(j.id))
          if let result = m.results[j.id] {
            Text(result).font(.callout).foregroundStyle(result.hasPrefix("Matches") ? Color.green : Color.orange)
          }
          if !j.expected.isEmpty {
            Button("Repair to a new copy…") { m.repair(j) }
          }
        }
        if j.canResume {
          Button("Replace link…") { m.replace(j) }
          Text("Saves a separate copy and preserves the partial file.").font(.caption)
            .foregroundStyle(.secondary)
        }
        Menu("Actions") { Actions(m: m, j: j) }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
    }.frame(width: 235).background(.quaternary.opacity(0.22))
  }
}
struct EmptyLibrary: View {
  @ObservedObject var m: Manager
  var body: some View {
    VStack(spacing: 16) {
      ZStack {
        Circle().fill(Color.blue.opacity(0.055)).frame(width: 152, height: 152)
        Circle().stroke(Color.blue.opacity(0.12), lineWidth: 1).frame(width: 122, height: 122)
        Image(systemName: m.jobs.isEmpty ? "arrow.down.to.line.compact" : m.scope.icon).font(
          .system(size: 46, weight: .medium)
        ).foregroundStyle(.white).frame(width: 84, height: 84).background(
          LinearGradient(
            colors: [Color.cyan, Color.blue, Color.indigo], startPoint: .topLeading,
            endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 25)
        ).shadow(color: .blue.opacity(0.24), radius: 12, y: 6)
      }
      Text(
        !m.ready ? "Connecting…" : m.jobs.isEmpty ? "Ready to download" : "No matching downloads"
      ).font(.title.bold())
      Text(
        m.jobs.isEmpty
          ? "Drop a link here or add one or more URLs." : "Try another filter or search."
      ).foregroundStyle(.secondary)
      HStack(spacing: 10) {
        Button("Add links…") { m.openDownloads() }.buttonStyle(.borderedProminent)
        Button("Paste links") { m.paste() }
      }.controlSize(.large).padding(.top, 4).disabled(!m.ready)
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
