// README 머리의 워드마크를 그린다.  사용법: swift scripts/make-brand.swift  → assets/wordmark.png
// 아이콘과 같은 코랄 → 핑크 → 보라 그라데이션을 글자 안에 채운다. 배경은 투명 (라이트·다크 모드 둘 다)
import AppKit

let width = 1800, height = 340
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

let base = NSFont.systemFont(ofSize: 250, weight: .black)
let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 250) } ?? base
let text = NSAttributedString(string: "SNAPMARK", attributes: [.font: font, .kern: 6])
let line = CTLineCreateWithAttributedString(text)
let bounds = CTLineGetImageBounds(line, ctx)

// 글자 모양을 클립으로 잡고 그 안에 그라데이션을 칠한다
ctx.textPosition = CGPoint(x: (CGFloat(width) - bounds.width) / 2 - bounds.minX,
                           y: (CGFloat(height) - bounds.height) / 2 - bounds.minY)
ctx.setTextDrawingMode(.clip)
CTLineDraw(line, ctx)

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let gradient = CGGradient(colorsSpace: space, colors: [
    CGColor(srgbRed: 1.00, green: 0.47, blue: 0.36, alpha: 1),
    CGColor(srgbRed: 0.96, green: 0.25, blue: 0.52, alpha: 1),
    CGColor(srgbRed: 0.42, green: 0.27, blue: 0.96, alpha: 1),
] as CFArray, locations: [0, 0.5, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: bounds.minX + 150, y: CGFloat(height)),
                       end: CGPoint(x: CGFloat(width) - 150, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
NSGraphicsContext.restoreGraphicsState()

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let out = root.appendingPathComponent("assets/wordmark.png")
try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
try rep.representation(using: .png, properties: [:])!.write(to: out)
print("wrote assets/wordmark.png")
