import AppKit

let rep = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: 1560, pixelsHigh: 680, bitsPerSample: 8, samplesPerPixel: 4,
  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor(white: 0.953, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: 1560, height: 680).fill()
let titles = ["DroidDrop", "装个包", "闪装"]
let legends = ["薄荷绿 · 手机直装", "暖橙 · 打开安装包", "蓝紫 · 快速安装"]
for i in 0..<3 {
  let x = CGFloat(268 + i * 512)
  NSColor.white.setFill()
  NSBezierPath(
    roundedRect: NSRect(x: x - 242, y: 28, width: 484, height: 624), xRadius: 42, yRadius: 42
  ).fill()
  let icon = NSImage(contentsOfFile: "build/option\(i+1)/icon_256x256@2x.png")!
  icon.draw(in: NSRect(x: x - 160, y: 305, width: 320, height: 320))
  func label(_ text: String, _ size: CGFloat, _ h: CGFloat, _ strong: Bool = false) {
    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: size, weight: strong ? .semibold : .regular),
      .foregroundColor: NSColor(white: strong ? 0.1 : 0.37, alpha: 1),
    ]
    (text as NSString).draw(
      at: NSPoint(x: x - (text as NSString).size(withAttributes: attrs).width / 2, y: h),
      withAttributes: attrs)
  }
  label("\(i+1)   " + titles[i], 40, 242, true)
  label(legends[i], 25, 189)
  NSColor(white: 0.92, alpha: 1).setFill()
  NSBezierPath(
    roundedRect: NSRect(x: x - 108, y: 68, width: 216, height: 80), xRadius: 40, yRadius: 40
  ).fill()
  for (j, name) in ["wifi", ["iphone", "shippingbox.fill", "bolt.fill"][i], "battery.75percent"]
    .enumerated()
  {
    let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)!
    let h: CGFloat = j == 1 ? 38 : 24
    let w = h * image.size.width / image.size.height
    image.draw(
      in: NSRect(x: x + CGFloat(j - 1) * 68 - w / 2, y: 108 - h / 2, width: w, height: h),
      from: .zero, operation: .sourceOver, fraction: j == 1 ? 1 : 0.45)
  }
  if i == 0 {
    NSImage(systemSymbolName: "arrow.down", accessibilityDescription: nil)!.draw(
      in: NSRect(x: x - 6, y: 99, width: 12, height: 17))
  }
}
NSGraphicsContext.current = nil
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "图标方案.png"))
