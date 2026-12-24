// Vẽ biểu tượng app cho iOS và Android cũ: swift tool/make_icons.swift
// Android 8 trở lên dùng bản vector trong res/drawable; sửa hình thì sửa cả hai.
import AppKit

func icon(_ side: Int, to path: String, rounded: Bool) throws {
  let space = CGColorSpace(name: CGColorSpace.sRGB)!
  let alpha: CGImageAlphaInfo = rounded ? .premultipliedLast : .noneSkipLast
  let context = CGContext(
    data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: alpha.rawValue)!
  // Hệ toạ độ 72 đơn vị, bằng phần nhìn thấy của biểu tượng Android 108 đơn vị.
  context.scaleBy(x: CGFloat(side) / 72, y: CGFloat(side) / 72)
  if rounded {
    let area = CGRect(x: 3, y: 3, width: 66, height: 66)
    context.addPath(CGPath(roundedRect: area, cornerWidth: 16, cornerHeight: 16, transform: nil))
    context.clip()
  }
  let colors = [
    CGColor(srgbRed: 0, green: 0.66, blue: 0.59, alpha: 1),
    CGColor(srgbRed: 0.04, green: 0.36, blue: 0.94, alpha: 1),
  ]
  context.drawLinearGradient(
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!,
    start: CGPoint(x: 0, y: 72), end: CGPoint(x: 72, y: 0), options: [])
  context.setLineWidth(6.5)
  context.setLineCap(.round)
  func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ alpha: CGFloat) {
    context.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha))
    context.strokeLineSegments(between: [CGPoint(x: x1, y: y1), CGPoint(x: x2, y: y2)])
  }
  line(36, 22, 36, 50, 1)
  line(22, 36, 50, 36, 1)
  line(10.5, 28, 10.5, 44, 0.8)
  line(61.5, 28, 61.5, 44, 0.8)
  let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
  try png.write(to: URL(fileURLWithPath: path))
}

for (folder, side) in ["mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192] {
  try icon(side, to: "android/app/src/main/res/mipmap-\(folder)/ic_launcher.png", rounded: true)
}
let folder = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
for name in try FileManager.default.contentsOfDirectory(atPath: folder) where name.hasSuffix(".png") {
  // Icon-App-83.5x83.5@2x.png: 83,5 điểm, gấp 2.
  let parts = name.dropFirst("Icon-App-".count).dropLast("x.png".count).split(separator: "@")
  let points = Double(parts[0].split(separator: "x")[0])!
  try icon(Int(points * Double(parts[1])!), to: "\(folder)/\(name)", rounded: false)
}
