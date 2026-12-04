import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
@testable import SnapmarkCore

// MARK: - 테스트용 이미지 도우미

typealias Pixel = (r: UInt8, g: UInt8, b: UInt8)

/// fill(x, y)로 칠한 이미지. y는 위에서부터.
func makeImage(width w: Int, height h: Int, fill: (Int, Int) -> Pixel) -> CGImage {
    var data = [UInt8](repeating: 255, count: w * h * 4)
    for y in 0..<h {
        for x in 0..<w {
            let p = fill(x, y)
            let i = (y * w + x) * 4
            data[i] = p.r; data[i + 1] = p.g; data[i + 2] = p.b; data[i + 3] = 255
        }
    }
    let ctx = CGContext(
        data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    return ctx.makeImage()!
}

/// (x, y) 픽셀. y는 위에서부터.
func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> Pixel {
    let w = image.width, h = image.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let ctx = CGContext(
        data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let i = (y * w + x) * 4
    return (data[i], data[i + 1], data[i + 2])
}

func isWhite(_ p: Pixel) -> Bool { p.r > 240 && p.g > 240 && p.b > 240 }
func isReddish(_ p: Pixel) -> Bool { p.r > 180 && p.g < 120 && p.b < 120 }
func isBlue(_ p: Pixel) -> Bool { p.b > 200 && p.r < 60 && p.g < 60 }

let white: Pixel = (255, 255, 255)

// MARK: - 좌표

@Test func rectIsNormalizedWhicheverWayYouDrag() {
    let r = Geometry.rect(from: CGPoint(x: 50, y: 40), to: CGPoint(x: 10, y: 90))
    #expect(r == CGRect(x: 10, y: 40, width: 40, height: 50))
}

@Test func frontmostWindowWinsWhenWindowsOverlap() {
    let front = CGRect(x: 0, y: 0, width: 100, height: 100)
    let back = CGRect(x: 0, y: 0, width: 300, height: 300)
    #expect(Geometry.frontmostRect(containing: CGPoint(x: 50, y: 50), in: [front, back]) == front)
    #expect(Geometry.frontmostRect(containing: CGPoint(x: 200, y: 200), in: [front, back]) == back)
    #expect(Geometry.frontmostRect(containing: CGPoint(x: 500, y: 500), in: [front, back]) == nil)
}

@Test func globalWindowFramesBecomeDisplayLocal() {
    // 두 번째 모니터가 주 화면 오른쪽(1440, 0)에 있을 때
    let r = Geometry.displayLocal(CGRect(x: 1500, y: 100, width: 200, height: 100), displayOrigin: CGPoint(x: 1440, y: 0))
    #expect(r == CGRect(x: 60, y: 100, width: 200, height: 100))
}

@Test func shiftSnapsLinesTo45Degrees() {
    let p = Geometry.constrained(from: .zero, to: CGPoint(x: 100, y: 8), tool: .line)
    #expect(abs(p.y) < 0.001)
    #expect(abs(p.x - hypot(100, 8)) < 0.001)
    let d = Geometry.constrained(from: .zero, to: CGPoint(x: 50, y: 45), tool: .arrow)
    #expect(abs(d.x - d.y) < 0.001)
}

@Test func shiftMakesSquaresInTheDragDirection() {
    let p = Geometry.constrained(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 40, y: 130), tool: .rectangle)
    #expect(p == CGPoint(x: 40, y: 160))
    #expect(Geometry.constrained(from: .zero, to: CGPoint(x: 7, y: 3), tool: .text) == CGPoint(x: 7, y: 3))
}

@Test func toolShortcutsRoundTrip() {
    for tool in Tool.allCases {
        #expect(Tool.forShortcut(tool.shortcut) == tool)
    }
}

// MARK: - 자르기

@Test func exportSizeIsSelectionInPixels() {
    let base = makeImage(width: 200, height: 100) { _, _ in white }
    let out = Renderer.export(base: base, scale: 2, selection: CGRect(x: 10, y: 10, width: 40, height: 20), annotations: [])
    #expect(out?.width == 80)
    #expect(out?.height == 40)
}

@Test func exportCropsTheSelectedRegion() {
    // 왼쪽 절반 빨강, 오른쪽 절반 파랑. 배율 2라 포인트로는 100 x 50
    let base = makeImage(width: 200, height: 100) { x, _ in x < 100 ? (230, 40, 40) : (20, 40, 240) }
    let out = Renderer.export(base: base, scale: 2, selection: CGRect(x: 60, y: 10, width: 30, height: 20), annotations: [])!
    #expect(isBlue(pixel(out, 0, 0)))
    #expect(isBlue(pixel(out, out.width - 1, out.height - 1)))
}

@Test func exportKeepsTopAndBottomInPlace() {
    // 위쪽 절반 빨강, 아래쪽 파랑. 뒤집혀서 저장되면 실패
    let base = makeImage(width: 100, height: 100) { _, y in y < 50 ? (230, 40, 40) : (20, 40, 240) }
    let out = Renderer.export(base: base, scale: 1, selection: CGRect(x: 0, y: 0, width: 100, height: 100), annotations: [])!
    #expect(isReddish(pixel(out, 50, 5)))
    #expect(isBlue(pixel(out, 50, 95)))
}

// MARK: - 주석

@Test func rectangleIsDrawnWhereItWasPlaced() {
    let base = makeImage(width: 200, height: 200) { _, _ in white }
    let rect = Annotation(shape: .rectangle(CGRect(x: 20, y: 10, width: 60, height: 20)), color: .red, lineWidth: 4)
    let out = Renderer.export(base: base, scale: 1, selection: CGRect(x: 0, y: 0, width: 200, height: 200), annotations: [rect])!
    #expect(isReddish(pixel(out, 50, 10)))   // 위 변
    #expect(isReddish(pixel(out, 20, 20)))   // 왼쪽 변
    #expect(isWhite(pixel(out, 50, 20)))     // 안쪽은 비어 있음
    #expect(isWhite(pixel(out, 50, 189)))    // 아래쪽엔 아무것도 없음 (뒤집힘 확인)
}

@Test func annotationsMoveWithTheSelection() {
    // 주석은 화면 좌표라서, 선택 영역을 잘라도 같은 화면 위치에 남아야 한다
    let base = makeImage(width: 200, height: 200) { _, _ in white }
    let line = Annotation(shape: .line(from: CGPoint(x: 100, y: 120), to: CGPoint(x: 180, y: 120)), color: .red, lineWidth: 4)
    let out = Renderer.export(base: base, scale: 1, selection: CGRect(x: 100, y: 100, width: 100, height: 100), annotations: [line])!
    #expect(isReddish(pixel(out, 40, 20)))
    #expect(isWhite(pixel(out, 40, 60)))
}

@Test func arrowHasShaftAndHead() {
    let base = makeImage(width: 100, height: 100) { _, _ in white }
    let arrow = Annotation(shape: .arrow(from: CGPoint(x: 10, y: 50), to: CGPoint(x: 90, y: 50)), color: .red, lineWidth: 3)
    let out = Renderer.export(base: base, scale: 1, selection: CGRect(x: 0, y: 0, width: 100, height: 100), annotations: [arrow])!
    #expect(isReddish(pixel(out, 40, 50)))   // 몸통
    #expect(isReddish(pixel(out, 86, 50)))   // 머리 끝 근처
    #expect(isReddish(pixel(out, 80, 47)))   // 머리는 몸통(두께 3)보다 넓다
    #expect(isWhite(pixel(out, 40, 47)))     // 몸통은 그 높이까지 안 닿는다
    #expect(isWhite(pixel(out, 40, 80)))
}

@Test func mosaicFlattensDetail() {
    // 1픽셀 간격 흑백 줄무늬. 모자이크 뒤에는 이웃 픽셀이 같은 색이어야 한다
    let base = makeImage(width: 64, height: 64) { x, _ in x % 2 == 0 ? (0, 0, 0) : (255, 255, 255) }
    #expect(pixel(base, 0, 0) != pixel(base, 1, 0))
    let mosaic = Annotation(shape: .mosaic(CGRect(x: 0, y: 0, width: 64, height: 64)))
    let out = Renderer.export(base: base, scale: 1, selection: CGRect(x: 0, y: 0, width: 64, height: 64), annotations: [mosaic])!
    let a = pixel(out, 0, 0), b = pixel(out, 1, 0)
    #expect(a.r == b.r && a.g == b.g && a.b == b.b)
}

@Test func strongerMosaicMakesBiggerBlocks() {
    // 가로 그라데이션. 약하면 8px 떨어진 픽셀이 다르고, 세면 같은 칸이다
    let base = makeImage(width: 64, height: 64) { x, _ in (UInt8(x * 4), 0, 0) }
    let all = CGRect(x: 0, y: 0, width: 64, height: 64)
    let weak = Renderer.export(base: base, scale: 1, selection: all, annotations: [Annotation(shape: .mosaic(all), mosaicBlock: 4)])!
    let strong = Renderer.export(base: base, scale: 1, selection: all, annotations: [Annotation(shape: .mosaic(all), mosaicBlock: 16)])!
    #expect(pixel(weak, 1, 5).r != pixel(weak, 9, 5).r)
    #expect(pixel(strong, 1, 5).r == pixel(strong, 9, 5).r)
}

@Test func windowCompositeHidesWhatCoveredIt() {
    // 배경(가리던 창) 빨강, 따로 찍은 창은 파랑. 합성하면 창 자리는 파랑, 밖은 그대로 빨강
    let base = makeImage(width: 200, height: 200) { _, _ in (230, 40, 40) }
    let window = makeImage(width: 100, height: 60) { _, _ in (20, 40, 240) }
    let out = Renderer.composite(base: base, window: window, windowFrame: CGRect(x: 10, y: 20, width: 50, height: 30), scale: 2)!
    #expect(out.width == 200 && out.height == 200)
    #expect(isBlue(pixel(out, 25, 45)))       // 창 왼쪽 위 근처 (픽셀 20,40부터)
    #expect(isBlue(pixel(out, 115, 95)))      // 창 오른쪽 아래 근처
    #expect(isReddish(pixel(out, 25, 150)))   // 창 아래쪽은 원래대로 (뒤집힘 확인)
    #expect(isReddish(pixel(out, 150, 45)))
}

@Test func sizeKindFollowsTheTool() {
    #expect(Sizes.kind(for: .mosaic) == .mosaic)
    #expect(Sizes.kind(for: .text) == .text)
    #expect(Sizes.kind(for: .arrow) == .stroke)
    #expect(Sizes.kind(for: nil) == .stroke)
}

@Test func sliderMapsBothWaysAndStaysInRange() {
    let r = Sizes.mosaic
    #expect(r.value(atFraction: 0) == r.min)
    #expect(r.value(atFraction: 1) == r.max)
    #expect(r.value(atFraction: -2) == r.min)
    #expect(r.value(atFraction: 5) == r.max)
    #expect(r.clamp(r.max + 10) == r.max)
    #expect(r.clamp(7.4) == 7)
    let v: CGFloat = 20
    #expect(r.value(atFraction: r.fraction(of: v)) == v)
}

@Test func textIsDrawnUprightNearItsOrigin() {
    let base = makeImage(width: 200, height: 100) { _, _ in white }
    let text = Annotation(shape: .text("Snap", origin: CGPoint(x: 10, y: 10)), color: .black, fontSize: 20)
    let out = Renderer.export(base: base, scale: 1, selection: CGRect(x: 0, y: 0, width: 200, height: 100), annotations: [text])!
    var inside = 0, below = 0
    for y in 0..<100 {
        for x in 0..<200 where !isWhite(pixel(out, x, y)) {
            if y >= 8 && y <= 40 { inside += 1 } else { below += 1 }
        }
    }
    #expect(inside > 30)   // 글자가 그려졌다
    #expect(below == 0)    // 엉뚱한 자리(뒤집힌 자리)에는 없다
}

@Test func textBoundsCoverTheTextAndGrowWithIt() {
    let short = Annotation(shape: .text("Hi", origin: CGPoint(x: 10, y: 20)), fontSize: 20).textBounds!
    let long = Annotation(shape: .text("Hello there", origin: CGPoint(x: 10, y: 20)), fontSize: 20).textBounds!
    #expect(short.minX == 10 && short.minY == 20)
    #expect(long.width > short.width)
    let twoLines = Annotation(shape: .text("a\nb", origin: .zero), fontSize: 20).textBounds!
    #expect(twoLines.height > short.height * 1.5)
    #expect(Annotation(shape: .rectangle(.zero)).textBounds == nil)
}

@Test func chosenFontIsUsedAndMissingFontFallsBack() {
    let mono = Renderer.font(size: 20, name: "Menlo-Bold")
    #expect((CTFontCopyPostScriptName(mono) as String) == "Menlo-Bold")
    let missing = Renderer.font(size: 20, name: "No-Such-Font-123")
    #expect((CTFontCopyPostScriptName(missing) as String) != "No-Such-Font-123")
    // 같은 글자라도 고정폭 서체는 폭이 다르다
    let a = Renderer.textBounds("iiii", origin: .zero, fontSize: 20, fontName: "Menlo-Bold").width
    let b = Renderer.textBounds("iiii", origin: .zero, fontSize: 20).width
    #expect(a != b)
}

@Test func tinyAnnotationsAreDropped() {
    #expect(Annotation.make(tool: .rectangle, from: .zero, to: CGPoint(x: 1, y: 1), color: .red)?.isMeaningful == false)
    #expect(Annotation.make(tool: .arrow, from: .zero, to: CGPoint(x: 30, y: 0), color: .red)?.isMeaningful == true)
    #expect(Annotation.make(tool: .text, from: .zero, to: .zero, color: .red) == nil)
}

// MARK: - 주석 고르기·옮기기

@Test func lineHitTestIsNearTheSegmentOnly() {
    let a = Annotation(shape: .arrow(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 100, y: 0)), lineWidth: 3)
    #expect(a.hitTest(CGPoint(x: 50, y: 4)))
    #expect(!a.hitTest(CGPoint(x: 50, y: 20)))
    #expect(!a.hitTest(CGPoint(x: 130, y: 0)))
}

@Test func rectangleHitTestIsTheBorderNotTheInside() {
    let a = Annotation(shape: .rectangle(CGRect(x: 0, y: 0, width: 100, height: 80)), lineWidth: 3)
    #expect(a.hitTest(CGPoint(x: 2, y: 40)))
    #expect(!a.hitTest(CGPoint(x: 50, y: 40)))
    let m = Annotation(shape: .mosaic(CGRect(x: 0, y: 0, width: 100, height: 80)))
    #expect(m.hitTest(CGPoint(x: 50, y: 40)))
}

@Test func ellipseHitTestFollowsTheOutline() {
    let a = Annotation(shape: .ellipse(CGRect(x: 0, y: 0, width: 100, height: 50)), lineWidth: 3)
    #expect(a.hitTest(CGPoint(x: 50, y: 1)))
    #expect(!a.hitTest(CGPoint(x: 50, y: 25)))
    #expect(!a.hitTest(CGPoint(x: 2, y: 2)))
}

@Test func topmostAnnotationWins() {
    let r = CGRect(x: 0, y: 0, width: 100, height: 100)
    let list = [Annotation(shape: .mosaic(r)), Annotation(shape: .mosaic(r))]
    #expect(annotationIndex(at: CGPoint(x: 50, y: 50), in: list) == 1)
    #expect(annotationIndex(at: CGPoint(x: 300, y: 50), in: list) == nil)
}

@Test func offsetMovesEveryShape() {
    let moved = Annotation(shape: .line(from: CGPoint(x: 1, y: 2), to: CGPoint(x: 3, y: 4))).offsetBy(dx: 10, dy: 20)
    #expect(moved.shape == .line(from: CGPoint(x: 11, y: 22), to: CGPoint(x: 13, y: 24)))
    let text = Annotation(shape: .text("hi", origin: CGPoint(x: 5, y: 5))).offsetBy(dx: -5, dy: 0)
    #expect(text.shape == .text("hi", origin: CGPoint(x: 0, y: 5)))
}

@Test func sizeMapsToTheRightProperty() {
    var a = Annotation(shape: .mosaic(CGRect(x: 0, y: 0, width: 10, height: 10)), lineWidth: 3, mosaicBlock: 10)
    a.size = 24
    #expect(a.mosaicBlock == 24 && a.lineWidth == 3)
}

@Test func handleResizeKeepsTheOppositeEdge() {
    let r = CGRect(x: 10, y: 10, width: 100, height: 50)
    #expect(Geometry.resize(r, handle: .bottomRight, to: CGPoint(x: 210, y: 110)) == CGRect(x: 10, y: 10, width: 200, height: 100))
    #expect(Geometry.resize(r, handle: .left, to: CGPoint(x: 0, y: 999)) == CGRect(x: 0, y: 10, width: 110, height: 50))
    // 반대쪽을 넘어가지 않고 최소 크기에서 멈춘다
    #expect(Geometry.resize(r, handle: .top, to: CGPoint(x: 0, y: 500)).height == 8)
}

// MARK: - 펜

@Test func penStrokeHitsNearItsPathAndMoves() {
    let pts = [CGPoint(x: 0, y: 0), CGPoint(x: 50, y: 40), CGPoint(x: 100, y: 0)]
    let a = Annotation(shape: .pen(pts), lineWidth: 3)
    #expect(a.isMeaningful)
    #expect(a.hitTest(CGPoint(x: 25, y: 21)))
    #expect(!a.hitTest(CGPoint(x: 50, y: 0)))
    #expect(a.bounds == CGRect(x: 0, y: 0, width: 100, height: 40))
    #expect(a.offsetBy(dx: 1, dy: 1).bounds.origin == CGPoint(x: 1, y: 1))
    #expect(!Annotation(shape: .pen([CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)])).isMeaningful)
    #expect(Tool.forShortcut("p") == .pen)
}

@Test func penPathIsSmoothedAndDrawn() throws {
    let pts = (0...40).map { i -> CGPoint in
        let t = CGFloat(i) / 40
        return CGPoint(x: 10 + t * 180, y: 50 + sin(t * .pi * 3) * 30 + (i % 2 == 0 ? 2 : -2))
    }
    let ctx = try #require(CGContext(data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    Renderer.draw(Annotation(shape: .pen(pts), color: .red, lineWidth: 4), ctx: ctx, base: nil, baseScale: 1)
    let image = try #require(ctx.makeImage())
    if let path = ProcessInfo.processInfo.environment["SNAPMARK_PEN_PNG"],
       let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil) {
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }
    #expect(!Renderer.smoothPath(pts).isEmpty)
}

// MARK: - 단축키

@Test func shortcutDisplayAndStoryboardName() {
    let r = ShortcutAction.record.defaultShortcut
    #expect(r.display == "⌥⇧R")
    #expect(r.storyboardName == "opt+shift+r")
    #expect(ShortcutAction.capture.defaultShortcut.display == "⌥A")
    #expect(Shortcut(keyCode: 20, command: true, control: true, shift: true).display == "⌃⇧⌘3")
}

@Test func shortcutValidation() {
    #expect(Shortcut(keyCode: 0, option: true).isValid)
    #expect(!Shortcut(keyCode: 0).isValid)                 // 글자만
    #expect(!Shortcut(keyCode: 0, shift: true).isValid)    // Shift + 글자는 입력과 겹친다
    #expect(Shortcut(keyCode: 120).isValid)                // F2 단독은 된다
    #expect(!Shortcut(keyCode: 999, option: true).isValid) // 모르는 키
}

@Test func shortcutConflicts() {
    let current = Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map { ($0, $0.defaultShortcut) })
    #expect(ShortcutAction.conflict(for: ShortcutAction.record.defaultShortcut, excluding: .capture, in: current) == .record)
    #expect(ShortcutAction.conflict(for: ShortcutAction.capture.defaultShortcut, excluding: .capture, in: current) == nil)
}
