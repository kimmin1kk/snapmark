import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import SnapmarkCore

@Suite struct ScrollStitcherTests {
    static let width = 120

    /// 줄 높이 12px짜리 "글자 줄"이 이어진 긴 문서 (줄마다 다른 무늬)
    static func document(height: Int) -> [[UInt8]] {
        var rng = SystemRandomNumberGenerator()
        var rows: [[UInt8]] = []
        var line: [UInt8] = []
        for y in 0..<height {
            if y % 12 == 0 { line = (0..<width).map { _ in UInt8.random(in: 0...255, using: &rng) } }
            // 줄 사이 2px는 흰 여백
            rows.append(y % 12 >= 10 ? [UInt8](repeating: 255, count: width) : line.map { $0 &+ UInt8(y % 12) })
        }
        return rows
    }

    static func band(_ value: UInt8, _ n: Int) -> [[UInt8]] {
        (0..<n).map { i in (0..<width).map { x in (x / 10 + i / 5) % 2 == 0 ? value : 255 - value } }
    }

    static func image(_ rows: [[UInt8]]) -> CGImage {
        var data = [UInt8]()
        for r in rows { for v in r { data += [v, v / 2, 255 - v, 255] } }
        let ctx = CGContext(data: &data, width: width, height: rows.count, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }

    static func gray(_ image: CGImage) -> [[UInt8]] {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let ctx = CGContext(data: &data, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return (0..<image.height).map { y in (0..<image.width).map { x in data[(y * image.width + x) * 4] } }
    }

    let doc = ScrollStitcherTests.document(height: 3000)
    let header = ScrollStitcherTests.band(30, 40)
    let footer = ScrollStitcherTests.band(200, 24)
    let visible = 330

    func view(at offset: Int) -> CGImage {
        Self.image(header + Array(doc[offset..<(offset + visible)]) + footer)
    }

    @Test func stitchesWithFixedHeaderAndFooter() throws {
        var s = ScrollStitcher()
        #expect(s.add(view(at: 0)) == .started)
        #expect(s.add(view(at: 0)) == .unchanged)
        #expect(s.add(view(at: 120)) == .appended(rows: 120))
        #expect(s.add(view(at: 300)) == .appended(rows: 180))
        #expect(s.add(view(at: 250)) == .unchanged)   // 위로 스크롤은 무시
        #expect(s.add(view(at: 300)) == .unchanged)
        #expect(s.add(view(at: 362)) == .appended(rows: 62))
        let out = try #require(s.compose())
        let expected = header + Array(doc[0..<(362 + visible)]) + footer
        #expect(out.height == expected.count)
        #expect(Self.gray(out) == expected)
    }

    @Test func tooFastIsLost() {
        var s = ScrollStitcher()
        _ = s.add(view(at: 0))
        #expect(s.add(view(at: 400)) == .lost)
        // 놓친 뒤에도 앞 장면 기준으로 이어 갈 수 있다
        #expect(s.add(view(at: 100)) == .appended(rows: 100))
    }

    @Test func stopsAtMaxHeight() {
        var s = ScrollStitcher(maxHeight: 500)
        _ = s.add(view(at: 0))
        #expect(s.add(view(at: 200)) == .appended(rows: 130))
        #expect(s.add(view(at: 300)) == .full)
    }

    @Test func singleFrameComposesAsIs() throws {
        var s = ScrollStitcher()
        _ = s.add(view(at: 0))
        let out = try #require(s.compose())
        #expect(out.height == 40 + 330 + 24)
    }
}

/// 실제 글자(안티에일리어싱, 같은 간격의 줄)로 된 문서: 줄 모양이 비슷해 가장 헷갈리기 쉬운 경우
@Suite struct ScrollStitcherTextTests {
    static func textPage(width: Int, height: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica" as CFString, 26, nil)
        let words = ["scroll", "capture", "stitch", "frame", "overlap", "header", "footer", "Snapmark", "row", "pixel", "같은", "줄", "간격"]
        var y = height - 40
        var i = 0
        while y > 20 {
            let line = (0..<6).map { k in words[(i * 7 + k * 3 + i / 5) % words.count] }.joined(separator: " ") + " \(i)"
            let attr = NSAttributedString(string: line, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
            ctx.textPosition = CGPoint(x: 20, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(attr), ctx)
            y -= 40
            i += 1
        }
        return ctx.makeImage()!
    }

    @Test func stitchesRealText() throws {
        let page = Self.textPage(width: 900, height: 4000)
        let viewH = 700
        func view(_ offset: Int) -> CGImage { page.cropping(to: CGRect(x: 0, y: offset, width: 900, height: viewH))! }
        var s = ScrollStitcher()
        var expected = 0
        for (k, offset) in [0, 240, 500, 760, 1100, 1430, 1700].enumerated() {
            let r = s.add(view(offset))
            if k == 0 { #expect(r == .started) } else { #expect(r == .appended(rows: offset - expected)) }
            expected = offset
        }
        let out = try #require(s.compose())
        #expect(out.height == 1700 + viewH)
        // 이어 붙인 결과가 원본 문서의 같은 부분과 픽셀 단위로 같다
        let original = page.cropping(to: CGRect(x: 0, y: 0, width: 900, height: out.height))!
        #expect(ScrollStitcherTests.gray(out) == ScrollStitcherTests.gray(original))
    }
}
