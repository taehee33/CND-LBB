// 앱 아이콘 생성: swift tools/make-icon.swift  → Resources/AppIcon.icns
// 화살표 끝이 과녁 한가운데 고정된 모습 = 움직이지 않는 클릭
import Cocoa
let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func rgb(_ h: Int, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: a)
}
let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
c.saveGState()
c.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: rgb(0, 0.3))
c.addPath(tile); c.setFillColor(rgb(0x0F5C5A)); c.fillPath()
c.restoreGState()
c.saveGState()
c.addPath(tile); c.clip()
c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [rgb(0x17807A), rgb(0x0B4A4C)] as CFArray, locations: nil)!,
                     start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
let tip = CGPoint(x: 476, y: 618)
for (r, w, a) in [(228.0, 30.0, 0.35), (132.0, 34.0, 1.0)] {
    c.setStrokeColor(rgb(0xF6C453, a)); c.setLineWidth(w)
    c.strokeEllipse(in: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2))
}
// 화살표 (끝점 기준 좌표)
let pts: [(Double, Double)] = [(0, 0), (0, -372), (86, -292), (146, -430), (218, -399), (158, -264), (276, -262)]
let arrow = CGMutablePath()
arrow.addLines(between: pts.map { CGPoint(x: tip.x + $0.0, y: tip.y + $0.1) }); arrow.closeSubpath()
c.setLineJoin(.round)
c.addPath(arrow); c.setStrokeColor(rgb(0x0D5554)); c.setLineWidth(76); c.strokePath()
c.addPath(arrow); c.setStrokeColor(rgb(0xFFFFFF)); c.setLineWidth(26); c.strokePath()
c.addPath(arrow); c.setFillColor(rgb(0xFFFFFF)); c.fillPath()
c.restoreGState()

let image = c.makeImage()!
let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(getpid()).iconset")
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] { for s in [1, 2] {
    let n = pt * s
    let k = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: image.colorSpace!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    k.interpolationQuality = .high
    k.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
    try! NSBitmapImageRep(cgImage: k.makeImage()!).representation(using: .png, properties: [:])!
        .write(to: set.appendingPathComponent("icon_\(pt)x\(pt)\(s == 2 ? "@2x" : "").png"))
} }
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try! p.run(); p.waitUntilExit()
try? FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
