import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = size * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = AffineTransform(scale: CGFloat(pixels) / 1024)
    (t as NSAffineTransform).concat()
    let bg = NSBezierPath(
      roundedRect: NSRect(x: 92, y: 92, width: 840, height: 840), xRadius: 190, yRadius: 190)
    let variant = CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "1"
    func polygon(_ points: [(CGFloat, CGFloat)], _ color: NSColor, _ radius: CGFloat = 12) {
      let shape = NSBezierPath()
      shape.move(to: NSPoint(x: points[0].0, y: points[0].1))
      for (x, y) in points.dropFirst() { shape.line(to: NSPoint(x: x, y: y)) }
      shape.close()
      shape.lineJoinStyle = .round
      shape.lineWidth = radius
      color.set()
      shape.fill()
      shape.stroke()
    }
    func rgb(_ hex: Int) -> NSColor {
      NSColor(
        srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    switch variant {
    case "2":
      NSGradient(colors: [rgb(0xf24e1d), rgb(0xff862a), rgb(0xffc554)])!.draw(in: bg, angle: 75)
      polygon([(512, 648), (738, 552), (512, 442), (286, 552)], rgb(0x92321c))
      polygon([(286, 552), (512, 442), (512, 210), (286, 323)], rgb(0xffdda2))
      polygon([(738, 552), (512, 442), (512, 210), (738, 323)], rgb(0xffae48))
      polygon([(286, 552), (512, 442), (431, 350), (208, 468)], rgb(0xfff3cd))
      polygon([(738, 552), (512, 442), (593, 350), (816, 468)], rgb(0xffe6ac))
      polygon(
        [(478, 796), (546, 796), (546, 663), (617, 663), (512, 553), (407, 663), (478, 663)],
        .white, 26)
    case "3":
      NSGradient(colors: [rgb(0x3022b8), rgb(0x6550fa), rgb(0x75beff)])!.draw(in: bg, angle: 65)
      polygon(
        [(579, 816), (280, 458), (473, 458), (400, 222), (752, 593), (548, 593)], rgb(0x3c24b4), 32)
      polygon([(584, 836), (285, 478), (478, 478), (405, 242), (757, 613), (553, 613)], .white, 29)
      polygon([(479, 478), (405, 242), (647, 497)], rgb(0xbff5ff), 20)
      polygon(
        [
          (715, 785), (732, 737), (778, 722), (732, 705), (715, 658), (699, 705), (651, 722),
          (699, 737),
        ], .white)
      polygon(
        [
          (313, 397), (326, 361), (361, 350), (326, 337), (313, 301), (301, 337), (267, 350),
          (301, 361),
        ], rgb(0xc2ffff))
    default:
      NSGradient(
        starting: NSColor(srgbRed: 0.02, green: 0.56, blue: 0.49, alpha: 1),
        ending: NSColor(srgbRed: 0.47, green: 1, blue: 0.79, alpha: 1))!.draw(in: bg, angle: 65)
      let phone = NSBezierPath(
        roundedRect: NSRect(x: 301, y: 199, width: 422, height: 626), xRadius: 88, yRadius: 88)
      NSColor(srgbRed: 0.02, green: 0.16, blue: 0.21, alpha: 1).setFill()
      phone.fill()
      let inset = NSBezierPath(
        roundedRect: NSRect(x: 330, y: 230, width: 364, height: 564), xRadius: 60, yRadius: 60)
      NSGradient(
        starting: NSColor(srgbRed: 0.03, green: 0.20, blue: 0.25, alpha: 1),
        ending: NSColor(srgbRed: 0.05, green: 0.29, blue: 0.32, alpha: 1))!.draw(
          in: inset, angle: 90)
      let green = NSColor(srgbRed: 0.42, green: 1, blue: 0.78, alpha: 1)
      green.setFill()
      NSBezierPath(
        roundedRect: NSRect(x: 463, y: 747, width: 98, height: 15), xRadius: 8, yRadius: 8
      )
      .fill()
      let arrow = NSBezierPath()
      arrow.lineWidth = 54
      arrow.lineJoinStyle = .round
      arrow.lineCapStyle = .round
      arrow.move(to: NSPoint(x: 512, y: 651))
      arrow.line(to: NSPoint(x: 512, y: 426))
      arrow.move(to: NSPoint(x: 410, y: 519))
      arrow.line(to: NSPoint(x: 512, y: 417))
      arrow.line(to: NSPoint(x: 614, y: 519))
      NSColor.white.setStroke()
      arrow.stroke()
      NSBezierPath(
        roundedRect: NSRect(x: 409, y: 302, width: 206, height: 33), xRadius: 17, yRadius: 17
      ).fill()
    }
    NSGraphicsContext.current = nil
    let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(name))
  }
}
func length(_ n: Int) -> Data {
  var v = UInt32(n).bigEndian
  return withUnsafeBytes(of: &v) { Data($0) }
}
var body = Data()
for (tag, size) in [
  ("icp4", "16"), ("ic11", "16@2x"), ("icp5", "32"), ("ic12", "32@2x"), ("ic07", "128"),
  ("ic13", "128@2x"), ("ic08", "256"), ("ic14", "256@2x"), ("ic09", "512"), ("ic10", "512@2x"),
] {
  let dim = size.split(separator: "@")[0]
  let bytes = try Data(contentsOf: dir.appendingPathComponent("icon_\(dim)x\(size).png"))
  body += Data(tag.utf8) + length(bytes.count + 8) + bytes
}
try (Data("icns".utf8) + length(body.count + 8) + body).write(
  to: URL(fileURLWithPath: CommandLine.arguments[2]))
