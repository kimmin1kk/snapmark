// 앱 아이콘을 코드로 그린다.  사용법: swift scripts/make-icon.swift  → Resources/AppIcon.icns
// 모양: 맥 아이콘 격자(1024 캔버스, 824 둥근 사각형)에 코랄→보라 그라데이션,
//       흰 뷰파인더 모서리 네 개와 그 안의 노란 형광펜 획 + 흰 화살표
import AppKit

let canvas: CGFloat = 1024

func render(size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let k = CGFloat(size) / canvas
    ctx.scaleBy(x: k, y: k)
    // 아래 좌표는 위가 0인 1024 격자로 쓴다
    ctx.translateBy(x: 0, y: canvas)
    ctx.scaleBy(x: 1, y: -1)

    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // 바닥 그림자
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 28, color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(shape)
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // 배경 그라데이션
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let colors = [
        CGColor(srgbRed: 1.00, green: 0.47, blue: 0.36, alpha: 1), // 코랄
        CGColor(srgbRed: 0.96, green: 0.25, blue: 0.52, alpha: 1), // 핑크
        CGColor(srgbRed: 0.42, green: 0.27, blue: 0.96, alpha: 1), // 보라
    ] as CFArray
    let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 140, y: 120), end: CGPoint(x: 900, y: 920), options: [])
    // 위쪽 은은한 광택
    let gloss = CGGradient(colorsSpace: space, colors: [
        CGColor(gray: 1, alpha: 0.22), CGColor(gray: 1, alpha: 0),
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gloss, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 560), options: [])
    ctx.restoreGState()

    // 뷰파인더 모서리
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
    ctx.setLineWidth(44)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let inset: CGFloat = 250, arm: CGFloat = 120
    let lo = inset, hi = canvas - inset
    for (x, y, dx, dy) in [(lo, lo, 1.0, 1.0), (hi, lo, -1.0, 1.0), (lo, hi, 1.0, -1.0), (hi, hi, -1.0, -1.0)] {
        ctx.move(to: CGPoint(x: x, y: y + dy * arm))
        ctx.addLine(to: CGPoint(x: x, y: y))
        ctx.addLine(to: CGPoint(x: x + dx * arm, y: y))
    }
    ctx.strokePath()

    // 형광펜 획 (반투명 노랑)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 0.86, blue: 0.2, alpha: 0.95))
    ctx.setLineWidth(58)
    ctx.move(to: CGPoint(x: 380, y: 615))
    ctx.addLine(to: CGPoint(x: 590, y: 615))
    ctx.strokePath()

    // 화살표 (왼쪽 아래 → 오른쪽 위)
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    ctx.setLineWidth(40)
    let from = CGPoint(x: 430, y: 560), to = CGPoint(x: 640, y: 360)
    let angle = atan2(to.y - from.y, to.x - from.x)
    let head: CGFloat = 120, spread = CGFloat.pi / 6.5
    ctx.move(to: from)
    ctx.addLine(to: CGPoint(x: to.x - cos(angle) * head * 0.6, y: to.y - sin(angle) * head * 0.6))
    ctx.strokePath()
    ctx.move(to: to)
    ctx.addLine(to: CGPoint(x: to.x - cos(angle - spread) * head, y: to.y - sin(angle - spread) * head))
    ctx.addLine(to: CGPoint(x: to.x - cos(angle + spread) * head, y: to.y - sin(angle + spread) * head))
    ctx.closePath()
    ctx.setLineWidth(16)
    ctx.drawPath(using: .fillStroke)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try render(size: 1024).write(to: root.appendingPathComponent("Resources/AppIcon.png"))

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try task.run()
task.waitUntilExit()
print(task.terminationStatus == 0 ? "wrote Resources/AppIcon.icns" : "iconutil failed")
