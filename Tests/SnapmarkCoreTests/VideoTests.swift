import CoreGraphics
import CoreImage
import Foundation
import Testing
@testable import SnapmarkCore

// MARK: - 타임라인

@Test func newProjectIsOneClipOfTheWholeRecording() {
    let p = VideoProject(sourceDuration: 10)
    #expect(p.clips.count == 1)
    #expect(p.outputDuration == 10)
    #expect(p.sourceTime(atOutput: 4) == 4)
}

@Test func splitThenDeleteCutsTheMiddle() {
    var p = VideoProject(sourceDuration: 10)
    let first = p.split(atOutput: 3), second = p.split(atOutput: 5)
    #expect(first && second)
    #expect(p.clips.count == 3)
    p.deleteClip(p.clips[1].id)            // 원본 3~5초를 잘라 냄
    #expect(abs(p.outputDuration - 8) < 1e-9)
    #expect(abs(p.sourceTime(atOutput: 3.5) - 5.5) < 1e-9)
    #expect(p.outputTime(atSource: 4) == nil)
    #expect(abs(p.outputTimeClamped(atSource: 4) - 3) < 1e-9)
}

@Test func speedChangesOutputLengthAndMapping() {
    var p = VideoProject(sourceDuration: 10)
    p.split(atOutput: 4)
    p.setSpeed(2, for: p.clips[1].id)      // 뒤 6초를 2배속 → 3초
    #expect(abs(p.outputDuration - 7) < 1e-9)
    #expect(abs(p.sourceTime(atOutput: 5) - 6) < 1e-9)
    #expect(abs((p.outputTime(atSource: 8) ?? -1) - 6) < 1e-9)
}

@Test func splitNearAnEdgeIsRefused() {
    var p = VideoProject(sourceDuration: 10)
    let nearStart = p.split(atOutput: 0.01), nearEnd = p.split(atOutput: 9.99)
    #expect(!nearStart && !nearEnd)
}

@Test func trimStaysInsideNeighbours() {
    var p = VideoProject(sourceDuration: 10)
    p.split(atOutput: 5)
    let a = p.clips[0].id, b = p.clips[1].id
    p.trimEnd(of: a, to: 7)                 // 뒤 클립 시작(5)을 넘을 수 없다
    #expect(p.clips[0].end == 5)
    p.trimStart(of: b, to: 6)
    #expect(p.clips[1].start == 6)
    p.trimStart(of: b, to: 100)             // 자기 끝을 넘을 수 없다
    #expect(abs(p.clips[1].start - (10 - VideoProject.minimumClip)) < 1e-9)
    let deletedUnknown = p.deleteClip(UUID())
    #expect(!deletedUnknown)
}

@Test func projectSurvivesJSON() throws {
    var p = VideoProject(sourceDuration: 12, look: .styled)
    p.zooms = [ZoomSegment(start: 1, end: 3, scale: 2.5)]
    p.look.background = .solid(.blue)
    let back = try JSONDecoder().decode(VideoProject.self, from: JSONEncoder().encode(p))
    #expect(back == p)
}

// MARK: - 확대

@Test func nearbyClicksBecomeOneZoom() {
    let clicks = [CursorSample(t: 2, x: 0.2, y: 0.3), CursorSample(t: 3, x: 0.25, y: 0.3), CursorSample(t: 9, x: 0.8, y: 0.8)]
    let z = Zoom.autoSegments(from: clicks, duration: 20)
    #expect(z.count == 2)
    #expect(abs(z[0].start - 1.5) < 1e-9 && abs(z[0].end - 4.5) < 1e-9)
    #expect(z.allSatisfy { $0.isAuto && $0.followsCursor })
}

@Test func zoomEasesInAndOut() {
    let seg = ZoomSegment(start: 2, end: 6, scale: 2, followsCursor: false, center: CGPoint(x: 0.5, y: 0.5))
    #expect(Zoom.state(atSource: 1, zooms: [seg], cursor: nil).scale == 1)
    #expect(Zoom.state(atSource: 4, zooms: [seg], cursor: nil).scale == 2)
    let entering = Zoom.state(atSource: 2.2, zooms: [seg], cursor: nil).scale
    #expect(entering > 1 && entering < 2)
}

@Test func zoomNeverShowsOutsideTheRecording() {
    // 커서가 오른쪽 아래 구석이어도 2배 확대 중심은 0.75를 넘지 않는다
    let cursor = CursorTrack(samples: (0...40).map { CursorSample(t: Double($0) * 0.1, x: 1, y: 1) })
    let seg = ZoomSegment(start: 0, end: 4, scale: 2, followsCursor: true)
    let s = Zoom.state(atSource: 2, zooms: [seg], cursor: cursor)
    #expect(abs(s.center.x - 0.75) < 1e-9 && abs(s.center.y - 0.75) < 1e-9)
}

// MARK: - 프레임 합성

private func pixel(_ img: CIImage, _ x: Int, _ yFromTop: Int, size: CGSize) -> (r: UInt8, g: UInt8, b: UInt8) {
    let ctx = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
    let cg = ctx.createCGImage(img, from: CGRect(origin: .zero, size: size))!
    let w = cg.width, h = cg.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let c = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    let i = (yFromTop * w + x) * 4
    return (data[i], data[i + 1], data[i + 2])
}

@Test func plainLookPassesFramesThrough() {
    let size = CGSize(width: 200, height: 100)
    let src = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(origin: .zero, size: size))
    let out = FrameCompositor.render(source: src, renderSize: size, sourceTime: 0, project: VideoProject(sourceDuration: 1), cursor: nil)
    #expect(out.extent == CGRect(origin: .zero, size: size))
    #expect(pixel(out, 5, 5, size: size).b > 240)
}

@Test func paddingShowsTheBackgroundAroundTheVideo() {
    let size = CGSize(width: 400, height: 300)
    let src = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(origin: .zero, size: size))
    var p = VideoProject(sourceDuration: 1)
    p.look = Look(background: .solid(RGBA(r: 1, g: 0, b: 0)), padding: 0.1, cornerRadius: 0.03, shadow: 0)
    let out = FrameCompositor.render(source: src, renderSize: size, sourceTime: 0, project: p, cursor: nil)
    let corner = pixel(out, 3, 3, size: size)
    let center = pixel(out, 200, 150, size: size)
    #expect(corner.r > 240 && corner.b < 20)      // 여백은 배경색
    #expect(center.b > 240 && center.r < 20)      // 가운데는 영상
}

@Test func zoomShowsOnlyTheZoomedPart() {
    // 왼쪽 절반 빨강, 오른쪽 절반 파랑. 오른쪽 가운데를 2배 확대하면 전부 파랑
    let size = CGSize(width: 400, height: 300)
    let red = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 200, height: 300))
    let blue = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 200, y: 0, width: 200, height: 300))
    let src = blue.composited(over: red)
    var p = VideoProject(sourceDuration: 10)
    p.zooms = [ZoomSegment(start: 0, end: 10, scale: 2, followsCursor: false, center: CGPoint(x: 0.75, y: 0.5))]
    let out = FrameCompositor.render(source: src, renderSize: size, sourceTime: 5, project: p, cursor: nil)
    #expect(pixel(out, 2, 150, size: size).b > 240)
    #expect(pixel(out, 397, 150, size: size).b > 240)
}
