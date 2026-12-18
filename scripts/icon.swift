import AppKit

for size in [16, 32, 128, 256, 512] {
  for scale in 1...2 {
    let n = size * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform()
    t.scale(by: CGFloat(n) / 1024)
    t.concat()
    let bg = NSBezierPath(
      roundedRect: NSRect(x: 80, y: 80, width: 864, height: 864), xRadius: 204, yRadius: 204)
    NSGradient(colors: [
      NSColor(srgbRed: 0.23, green: 0.8, blue: 1, alpha: 1),
      NSColor(srgbRed: 0.09, green: 0.39, blue: 1, alpha: 1),
      NSColor(srgbRed: 0.21, green: 0.1, blue: 0.81, alpha: 1),
    ])!.draw(in: bg, angle: -65)
    NSColor.white.setStroke()
    let line = NSBezierPath()
    line.lineWidth = 78
    line.lineCapStyle = .round
    line.lineJoinStyle = .round
    line.move(to: NSPoint(x: 512, y: 785))
    line.line(to: NSPoint(x: 512, y: 420))
    line.move(to: NSPoint(x: 362, y: 552))
    line.line(to: NSPoint(x: 512, y: 400))
    line.line(to: NSPoint(x: 662, y: 552))
    line.stroke()
    let tray = NSBezierPath()
    tray.lineWidth = 70
    tray.lineCapStyle = .round
    tray.move(to: NSPoint(x: 254, y: 405))
    tray.curve(
      to: NSPoint(x: 377, y: 246), controlPoint1: NSPoint(x: 254, y: 270),
      controlPoint2: NSPoint(x: 300, y: 246))
    tray.line(to: NSPoint(x: 647, y: 246))
    tray.curve(
      to: NSPoint(x: 770, y: 405), controlPoint1: NSPoint(x: 724, y: 246),
      controlPoint2: NSPoint(x: 770, y: 270))
    tray.stroke()
    NSGraphicsContext.current = nil
    let suffix = scale == 1 ? "" : "@2x"
    try rep.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: ".build/UDM.iconset/icon_\(size)x\(size)\(suffix).png"))
  }
}
