import CoreGraphics
import CoreImage
import Foundation
import Testing
@testable import SnapmarkCore

@Suite struct CaptionStyleTests {
    @Test func restyleChangesOnlyAutoCaptions() {
        var p = VideoProject()
        p.texts = [
            TextOverlay(text: "auto", at: 0, position: CGPoint(x: 0.3, y: 0.5), isAutoCaption: true),
            TextOverlay(text: "title", at: 0, size: 0.1, position: CGPoint(x: 0.3, y: 0.5)),
        ]
        CaptionStyle.bold.restyleAutoCaptions(in: &p)
        #expect(p.captionStyle == .bold)
        #expect(p.texts[0].outline && !p.texts[0].boxed)
        #expect(p.texts[0].fontName == CaptionStyle.bold.fontName)
        #expect(p.texts[0].position == CGPoint(x: 0.5, y: CaptionStyle.bold.y))
        #expect(p.texts[1].size == 0.1 && p.texts[1].boxed && !p.texts[1].outline)
    }

    @Test func applyWithoutPositionKeepsPlace() {
        var t = TextOverlay(text: "x", at: 0, position: CGPoint(x: 0.2, y: 0.3))
        CaptionStyle.top.apply(to: &t, position: false)
        #expect(t.position == CGPoint(x: 0.2, y: 0.3))
        #expect(t.size == CaptionStyle.top.size)
    }

    @Test func newCaptionsUseProjectStyle() {
        var p = VideoProject.recording(duration: 10, width: 640, height: 360, hasAudio: true)
        p.captionStyle = .minimal
        let words = [SpokenWord(text: "hello", start: 1, end: 2)]
        let out = Captions.overlays(for: words, asset: VideoProject.recordingAssetID, in: p)
        #expect(out.count == 1)
        #expect(out[0].isAutoCaption && out[0].outline && out[0].size == CaptionStyle.minimal.size)
    }

    @Test func oldProjectsDecodeWithClassicAndNoOutline() throws {
        let json = #"{"texts":[{"text":"a","at":0}]}"#.data(using: .utf8)!
        let p = try JSONDecoder().decode(VideoProject.self, from: json)
        #expect(p.captionStyle == .classic)
        #expect(p.texts[0].outline == false)
        let again = try JSONDecoder().decode(VideoProject.self, from: JSONEncoder().encode({ var q = p; q.captionStyle = .bold; return q }()))
        #expect(again.captionStyle == .bold)
    }

    /// 테두리를 켜면 흰 글자 둘레에 어두운 픽셀이 생긴다
    @Test func outlineDrawsDarkEdge() throws {
        func darkCount(outline: Bool) throws -> (Int, Int) {
            let t = TextOverlay(text: "OOO", at: 0, size: 0.3, color: .white, position: CGPoint(x: 0.5, y: 0.5), boxed: false, outline: outline)
            let canvas = CGSize(width: 400, height: 200)
            let img = try #require(FrameCompositor.textImage(t, canvas: canvas))
            var px = [UInt8](repeating: 0, count: 400 * 200 * 4)
            CIContext().render(img, toBitmap: &px, rowBytes: 400 * 4, bounds: CGRect(origin: .zero, size: canvas),
                               format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            var dark = 0, white = 0
            for i in stride(from: 0, to: px.count, by: 4) where px[i + 3] > 200 {
                if px[i] < 60 { dark += 1 } else if px[i] > 230 { white += 1 }
            }
            return (dark, white)
        }
        let plain = try darkCount(outline: false), outlined = try darkCount(outline: true)
        #expect(plain.0 == 0)
        #expect(outlined.0 > 200)
        // 글자 안은 여전히 흰색이어야 한다 (테두리가 글자를 덮으면 안 된다)
        #expect(outlined.1 > plain.1 / 2)
    }
}
