import CoreGraphics
import CoreImage
import Foundation
import Testing
@testable import SnapmarkCore

private func recording(_ duration: Double = 10) -> VideoProject {
    VideoProject.recording(duration: duration, width: 400, height: 300, hasAudio: true)
}

// MARK: - 타임라인

@Test func newProjectIsOneClipOfTheWholeRecording() {
    let p = recording()
    #expect(p.clips.count == 1)
    #expect(p.outputDuration == 10)
    #expect(p.sourceTime(atOutput: 4) == 4)
}

@Test func splitThenDeleteCutsTheMiddle() {
    var p = recording()
    let first = p.split(atOutput: 3), second = p.split(atOutput: 5)
    #expect(first && second)
    p.deleteClip(p.clips[1].id)            // 원본 3~5초를 잘라 냄
    #expect(abs(p.outputDuration - 8) < 1e-9)
    #expect(abs(p.sourceTime(atOutput: 3.5) - 5.5) < 1e-9)
    #expect(p.outputTime(atSource: 4) == nil)
    #expect(abs(p.outputTimeClamped(atSource: 4) - 3) < 1e-9)
}

@Test func speedChangesOutputLengthAndMapping() {
    var p = recording()
    p.split(atOutput: 4)
    p.setSpeed(2, for: p.clips[1].id)      // 뒤 6초를 2배속 → 3초
    #expect(abs(p.outputDuration - 7) < 1e-9)
    #expect(abs(p.sourceTime(atOutput: 5) - 6) < 1e-9)
    #expect(abs((p.outputTime(atSource: 8) ?? -1) - 6) < 1e-9)
}

@Test func splitNearAnEdgeIsRefused() {
    var p = recording()
    let nearStart = p.split(atOutput: 0.01), nearEnd = p.split(atOutput: 9.99)
    #expect(!nearStart && !nearEnd)
}

@Test func trimStaysInsideTheMedia() {
    var p = recording()
    let id = p.clips[0].id
    p.trimEnd(of: id, to: 50)               // 녹화 길이(10초)를 넘을 수 없다
    #expect(p.clips[0].end == 10)
    p.trimStart(of: id, to: -3)
    #expect(p.clips[0].start == 0)
    p.trimStart(of: id, to: 100)
    #expect(abs(p.clips[0].start - (10 - VideoProject.minimumClip)) < 1e-9)
}

@Test func draggingAnEdgeTrimsInsideTheMedia() {
    var p = recording(10)
    p.split(atOutput: 6)
    let origin = p.clips[0]                                    // 원본 0~6초
    p.resizeEnd(of: origin, byOutput: -2, stretch: false)      // 2초 줄이면 그냥 자른다
    #expect(abs(p.clips[0].end - 4) < 1e-9 && p.clips[0].speed == 1)
}

@Test func stretchingPastTheMediaEndSlowsTheClipDown() {
    var p = recording(10)
    let origin = p.clips[0]                                    // 원본 전체 10초
    p.resizeEnd(of: origin, byOutput: 10, stretch: false)      // 원본보다 10초 더 늘리면 0.5배속
    #expect(p.clips[0].end == 10)
    #expect(abs(p.clips[0].speed - 0.5) < 1e-9)
    #expect(abs(p.outputDuration - 20) < 1e-9)
}

@Test func optionDragChangesSpeedWithoutCutting() {
    var p = recording(10)
    let origin = p.clips[0]
    p.resizeEnd(of: origin, byOutput: -5, stretch: true)       // ⌥로 반으로 줄이면 2배속, 원본은 그대로
    #expect(p.clips[0].start == 0 && p.clips[0].end == 10)
    #expect(abs(p.clips[0].speed - 2) < 1e-9)
    p.resizeStart(of: p.clips[0], byOutput: -5, stretch: true) // 앞쪽으로 5초 늘리면 다시 1배속
    #expect(abs(p.clips[0].speed - 1) < 1e-9)
    p.resizeStart(of: p.clips[0], byOutput: -10, stretch: false) // 원본 처음을 넘겨 늘리면 느려진다
    #expect(abs(p.clips[0].speed - 0.5) < 1e-9)
}

@Test func clipsFromDifferentMediaPlayInOrderAndCanBeReordered() {
    var p = recording(4)
    let image = MediaAsset(kind: .image, path: "/tmp/a.png", name: "a", width: 100, height: 100)
    p.assets.append(image)
    let imageClip = p.insertClip(asset: image.id)!            // 녹화 4초 + 이미지 3초
    #expect(abs(p.outputDuration - 7) < 1e-9)
    #expect(p.locate(atOutput: 5)?.clip.assetID == image.id)
    p.moveClip(imageClip, to: 0)                               // 이미지를 맨 앞으로
    #expect(p.clips[0].id == imageClip)
    #expect(p.locate(atOutput: 1)?.clip.assetID == image.id)
    #expect(abs((p.outputTime(atSource: 1) ?? -1) - 4) < 1e-9) // 녹화 1초는 이제 출력 4초
    #expect(p.insertionIndex(atOutput: 0.2) == 0)
    #expect(p.insertionIndex(atOutput: 6.9) == 2)
}

@Test func imageClipsStretchWhenTrimmed() {
    var p = VideoProject()
    let image = MediaAsset(kind: .image, path: "/tmp/a.png", name: "a", width: 100, height: 100)
    p.assets = [image]
    let id = p.insertClip(asset: image.id)!
    p.trimEnd(of: id, to: 12)               // 이미지는 길이 제한이 없다
    #expect(p.clips[0].end == 12)
}

@Test func audioAndTextExtendTheOutput() {
    var p = recording(4)
    let music = MediaAsset(kind: .audio, path: "/tmp/m.m4a", name: "m", duration: 20, hasAudio: true)
    p.assets.append(music)
    let a = p.insertAudio(asset: music.id, at: 1)!
    #expect(abs(p.outputDuration - 21) < 1e-9)
    p.trimAudioEnd(a, to: 5)                 // 1초부터 5초 동안
    #expect(abs(p.outputDuration - 6) < 1e-9)
    p.trimAudioStart(a, to: 2)               // 앞을 2초 자르면 시작 시간도 따라 밀린다
    #expect(p.audioClips[0].at == 3 && p.audioClips[0].start == 2)
    p.texts.append(TextOverlay(text: "끝", at: 7, duration: 2))
    #expect(abs(p.outputDuration - 9) < 1e-9)
    #expect(p.texts(atOutput: 8).count == 1 && p.texts(atOutput: 9.5).isEmpty)
}

@Test func removingMediaRemovesWhereItIsUsed() {
    var p = recording(4)
    let image = MediaAsset(kind: .image, path: "/tmp/a.png", name: "a")
    p.assets.append(image)
    p.insertClip(asset: image.id)
    p.insertClip(asset: image.id)
    #expect(p.usageCount(of: image.id) == 2)
    p.removeAsset(image.id)
    #expect(p.clips.count == 1 && p.assets.count == 1)
}

@Test func aspectRatioKeepsTheLongSide() {
    let src = CGSize(width: 2880, height: 1800)
    #expect(AspectRatio.original.canvasSize(for: src) == src)
    #expect(AspectRatio.landscape16x9.canvasSize(for: src) == CGSize(width: 2880, height: 1620))
    #expect(AspectRatio.portrait9x16.canvasSize(for: src) == CGSize(width: 1620, height: 2880))
    #expect(AspectRatio.square.canvasSize(for: src) == CGSize(width: 2880, height: 2880))
}

@Test func projectSurvivesJSON() throws {
    var p = recording(12)
    p.look = .styled
    p.aspect = .portrait9x16
    p.zooms = [ZoomSegment(start: 1, end: 3, scale: 2.5)]
    p.texts = [TextOverlay(text: "안녕", at: 1, fontName: "Menlo-Bold")]
    let back = try JSONDecoder().decode(VideoProject.self, from: JSONEncoder().encode(p))
    #expect(back == p)
}

@Test func oldProjectFilesStillOpen() throws {
    // v0.3 형식: 녹화 하나, sourceDuration, 클립과 확대에 assetID 없음
    let json = """
    {"sourceDuration":6,"clips":[{"id":"\(UUID().uuidString)","start":0,"end":2.5,"speed":1}],
     "zooms":[{"id":"\(UUID().uuidString)","start":1,"end":2,"scale":2,"followsCursor":true,"center":[0.5,0.5],"isAuto":true}],
     "look":{"background":{"none":{}},"padding":0,"cornerRadius":0,"shadow":0},"volume":1,"muted":false}
    """
    let p = try JSONDecoder().decode(VideoProject.self, from: Data(json.utf8))
    #expect(p.assets.count == 1 && p.assets[0].isRecording && p.assets[0].duration == 6)
    #expect(p.clips[0].assetID == VideoProject.recordingAssetID)
    #expect(p.zooms[0].assetID == VideoProject.recordingAssetID)
    #expect(p.aspect == .original)
}

// MARK: - 확대

@Test func zoomsCanBeMovedAndResizedOnTheTimeline() {
    var p = recording(10)
    p.split(atOutput: 5)
    p.setSpeed(2, for: p.clips[1].id)                          // 원본 5~10초가 출력 5~7.5초
    p.zooms = [ZoomSegment(start: 1, end: 3, scale: 2, isAuto: true)]
    let id = p.zooms[0].id
    p.moveZoom(id, toOutputStart: 6)                           // 출력 6초 = 원본 7초
    #expect(abs(p.zooms[0].start - 7) < 1e-9 && abs(p.zooms[0].end - 9) < 1e-9)
    #expect(!p.zooms[0].isAuto)
    p.moveZoom(id, toOutputStart: 7.4)                         // 원본 9.8초부터면 넘치니 끝(10초)에 맞춘다
    #expect(abs(p.zooms[0].end - 10) < 1e-9 && abs(p.zooms[0].start - 8) < 1e-9)
    p.resizeZoom(id, start: true, toOutput: 6.5)               // 앞끝을 출력 6.5초(원본 8초)로
    #expect(abs(p.zooms[0].start - 8) < 1e-9)
    p.resizeZoom(id, start: false, toOutput: 5.0)              // 뒤끝이 앞끝보다 앞으로 가면 최소 길이만 남긴다
    #expect(abs(p.zooms[0].end - 8.3) < 1e-9)
}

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

private func solid(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ size: CGSize) -> CIImage {
    CIImage(color: CIColor(red: r, green: g, blue: b)).cropped(to: CGRect(origin: .zero, size: size))
}

private let size = CGSize(width: 400, height: 300)

@Test func plainLookPassesFramesThrough() {
    let out = FrameCompositor.render(outputTime: 1, canvas: size, project: recording(), inputs: FrameInputs(mainFrame: solid(0, 0, 1, size)))
    #expect(out.extent == CGRect(origin: .zero, size: size))
    #expect(pixel(out, 5, 5, size: size).b > 240)
}

@Test func paddingShowsTheBackgroundAroundTheVideo() {
    var p = recording()
    p.look = Look(background: .solid(RGBA(r: 1, g: 0, b: 0)), padding: 0.1, cornerRadius: 0.03, shadow: 0)
    let out = FrameCompositor.render(outputTime: 1, canvas: size, project: p, inputs: FrameInputs(mainFrame: solid(0, 0, 1, size)))
    #expect(pixel(out, 3, 3, size: size).r > 240)
    #expect(pixel(out, 200, 150, size: size).b > 240)
}

@Test func zoomShowsOnlyTheZoomedPart() {
    let red = solid(1, 0, 0, CGSize(width: 200, height: 300))
    let blue = solid(0, 0, 1, CGSize(width: 200, height: 300)).transformed(by: CGAffineTransform(translationX: 200, y: 0))
    var p = recording()
    p.zooms = [ZoomSegment(start: 0, end: 10, scale: 2, followsCursor: false, center: CGPoint(x: 0.75, y: 0.5))]
    let out = FrameCompositor.render(outputTime: 5, canvas: size, project: p, inputs: FrameInputs(mainFrame: blue.composited(over: red)))
    #expect(pixel(out, 2, 150, size: size).b > 240)
    #expect(pixel(out, 397, 150, size: size).b > 240)
}

@Test func portraitCanvasLetterboxesALandscapeRecording() {
    var p = recording()
    p.aspect = .portrait9x16
    let canvas = p.canvasSize                                   // 400x300 → 226x400 근처 (짝수)
    #expect(canvas.height > canvas.width)
    let out = FrameCompositor.render(outputTime: 1, canvas: canvas, project: p, inputs: FrameInputs(mainFrame: solid(0, 0, 1, size)))
    #expect(pixel(out, Int(canvas.width / 2), 5, size: canvas).b < 20)                    // 위쪽은 배경(검정)
    #expect(pixel(out, Int(canvas.width / 2), Int(canvas.height / 2), size: canvas).b > 240) // 가운데는 영상
}

@Test func imageClipsShowTheImage() {
    var p = VideoProject()
    let image = MediaAsset(kind: .image, path: "/tmp/a.png", name: "a", width: 400, height: 300)
    p.assets = [image]
    p.insertClip(asset: image.id)
    let out = FrameCompositor.render(outputTime: 1, canvas: size, project: p, inputs: FrameInputs(images: [image.id: solid(0, 1, 0, size)]))
    #expect(pixel(out, 200, 150, size: size).g > 240)
}

@Test func fadeInStartsFromTheBackground() {
    var p = recording()
    p.clips[0].fadeIn = 1
    let start = FrameCompositor.render(outputTime: 0, canvas: size, project: p, inputs: FrameInputs(mainFrame: solid(1, 1, 1, size)))
    let half = FrameCompositor.render(outputTime: 0.5, canvas: size, project: p, inputs: FrameInputs(mainFrame: solid(1, 1, 1, size)))
    #expect(pixel(start, 200, 150, size: size).r < 15)
    let mid = pixel(half, 200, 150, size: size).r
    #expect(mid > 60 && mid < 200)
}

@Test func textIsDrawnOnlyWhileItIsOn() {
    var p = recording()
    p.texts = [TextOverlay(text: "WWWW", at: 2, duration: 2, size: 0.15, color: .white, position: CGPoint(x: 0.5, y: 0.5), boxed: false)]
    let black = solid(0, 0, 0, size)
    func whitePixels(_ img: CIImage) -> Int {
        var n = 0
        for x in stride(from: 100, to: 300, by: 4) where pixel(img, x, 150, size: size).r > 200 { n += 1 }
        return n
    }
    let before = FrameCompositor.render(outputTime: 1, canvas: size, project: p, inputs: FrameInputs(mainFrame: black))
    let during = FrameCompositor.render(outputTime: 3, canvas: size, project: p, inputs: FrameInputs(mainFrame: black))
    #expect(whitePixels(before) == 0)
    #expect(whitePixels(during) > 3)
}

// MARK: - 모자이크·복사

@Test func blurRegionHidesOnlyItsArea() {
    // 1픽셀 간격 흑백 줄무늬. 왼쪽 위 영역만 모자이크하면 그 안은 이웃 픽셀이 같아지고, 밖은 그대로
    let stripes = CIFilter(name: "CIStripesGenerator", parameters: [
        "inputColor0": CIColor.black, "inputColor1": CIColor.white, "inputWidth": 1, "inputSharpness": 1,
    ])!.outputImage!.cropped(to: CGRect(origin: .zero, size: size))
    var p = recording()
    p.blurs = [BlurRegion(at: 0, duration: 5, rect: CGRect(x: 0, y: 0, width: 0.5, height: 0.5), style: .pixelate, strength: 1)]
    let out = FrameCompositor.render(outputTime: 1, canvas: size, project: p, inputs: FrameInputs(mainFrame: stripes))
    let a = pixel(out, 20, 20, size: size), b = pixel(out, 21, 20, size: size)
    #expect(a.r == b.r)                                        // 안쪽: 뭉개짐
    let c = pixel(out, 300, 250, size: size), d = pixel(out, 301, 250, size: size)
    #expect(c.r != d.r)                                        // 바깥: 줄무늬 그대로
    let later = FrameCompositor.render(outputTime: 6, canvas: size, project: p, inputs: FrameInputs(mainFrame: stripes))
    #expect(pixel(later, 20, 20, size: size).r != pixel(later, 21, 20, size: size).r) // 끝난 뒤에는 안 가린다
}

@Test func contentGeometryFollowsPaddingAndZoom() {
    var p = recording()                                         // 400x300
    p.look = Look(background: .gradient(0), padding: 0.1)
    let g = FrameCompositor.contentGeometry(outputTime: 1, canvas: size, project: p, cursors: [:])!
    #expect(abs(g.rect.minY - 30) < 0.5 && abs(g.rect.height - 240) < 0.5) // 짧은 변 300의 10% 여백
    #expect(g.window == CGRect(x: 0, y: 0, width: 1, height: 1))
    p.zooms = [ZoomSegment(start: 0, end: 10, scale: 2, followsCursor: false, center: CGPoint(x: 0.5, y: 0.5))]
    let z = FrameCompositor.contentGeometry(outputTime: 5, canvas: size, project: p, cursors: [:])!
    #expect(abs(z.window.width - 0.5) < 1e-9 && abs(z.window.minX - 0.25) < 1e-9)
}

@Test func copiedItemsPasteAtTheGivenTimeWithNewIDs() {
    var p = recording(10)
    let text = TextOverlay(text: "a", at: 1)
    p.texts = [text]
    let pasted = p.paste(.text(text), atOutput: 6)
    guard case .text(let t)? = pasted else { Issue.record("text not pasted"); return }
    #expect(t.id != text.id && t.at == 6 && p.texts.count == 2)

    p.split(atOutput: 5)
    let clip = p.clips[0]                                       // 0~5초
    p.paste(.clip(clip), atOutput: 10)                           // 맨 끝에 붙는다
    #expect(p.clips.count == 3 && p.clips[2].start == 0 && p.clips[2].id != clip.id)
    #expect(abs(p.outputDuration - 15) < 1e-9)

    let zoom = ZoomSegment(start: 1, end: 3)
    p.zooms = [zoom]
    p.paste(.zoom(zoom), atOutput: 7)                            // 출력 7초 = 두 번째 클립의 원본 7초
    #expect(p.zooms.count == 2 && p.zooms.contains { abs($0.start - 7) < 1e-9 && abs($0.end - 9) < 1e-9 })

    let blur = BlurRegion(at: 0)
    p.blurs = [blur]
    p.paste(.blur(blur), atOutput: p.outputEnd(of: .blur(blur)))  // 복제: 바로 뒤
    #expect(p.blurs.count == 2 && p.blurs[1].at == 3)
    p.remove(.blur(p.blurs[1]))
    #expect(p.blurs.count == 1)
}

// MARK: - 클릭 표시

@Test func ripplesShowOnlyRightAfterAClick() {
    let clicks = [CursorSample(t: 1, x: 0.3, y: 0.4), CursorSample(t: 3, x: 0.7, y: 0.6)]
    let on = ClickEffect.on
    #expect(on.ripples(atSource: 0.9, clicks: clicks).isEmpty)
    let r = on.ripples(atSource: 1.25, clicks: clicks)
    #expect(r.count == 1 && r[0].point == CGPoint(x: 0.3, y: 0.4) && abs(r[0].progress - 0.5) < 1e-9)
    #expect(on.ripples(atSource: 1 + ClickEffect.duration, clicks: clicks).isEmpty)
    #expect(ClickEffect().ripples(atSource: 1.25, clicks: clicks).isEmpty) // 꺼져 있으면 없음
}

@Test func clickEffectIsOnForNewRecordingsAndOffForOldProjects() throws {
    #expect(VideoProject.recording(duration: 5, width: 100, height: 100, hasAudio: false).clickEffect.enabled)
    let old = try JSONDecoder().decode(VideoProject.self, from: Data(#"{"assets":[],"clips":[]}"#.utf8))
    #expect(!old.clickEffect.enabled)
    let partial = try JSONDecoder().decode(VideoProject.self, from: Data(#"{"clickEffect":{"enabled":true}}"#.utf8))
    #expect(partial.clickEffect.enabled && partial.clickEffect.size == ClickEffect().size)
}

@Test func rippleIsDrawnAtTheClick() {
    let size = CGSize(width: 200, height: 100)
    let base = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: CGRect(origin: .zero, size: size))
    let drawn = FrameCompositor.drawRipple(at: CGPoint(x: 0.5, y: 0.5), progress: 0.1, effect: .on, over: base, size: size)
    #expect(drawn.extent == base.extent)
    // 가운데 근처 픽셀이 흰색이 아니어야 한다
    var px = [UInt8](repeating: 0, count: 4)
    CIContext().render(drawn, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 100, y: 50, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    #expect(px[1] < 250)
}

// MARK: - 마이크 분리

@Test func micFieldsDecodeWithDefaultsAndRoundTrip() throws {
    let old = try JSONDecoder().decode(Clip.self, from: Data(#"{"id":"22222222-0000-0000-0000-000000000001","start":0,"end":2}"#.utf8))
    #expect(old.micVolume == 1)
    var project = VideoProject.recording(duration: 5, width: 100, height: 100, hasAudio: true)
    #expect(project.assets[0].micPath == nil)
    project.assets[0].micPath = "mic.m4a"
    project.clips[0].micVolume = 0.4
    let back = try JSONDecoder().decode(VideoProject.self, from: JSONEncoder().encode(project))
    #expect(back.assets[0].micPath == "mic.m4a" && back.clips[0].micVolume == 0.4)
    #expect(back.assets[0].micURL(relativeTo: URL(fileURLWithPath: "/tmp/rec"))?.path == "/tmp/rec/mic.m4a")
}

// MARK: - 전환

@Test func transitionOverlapsClipsAndShortensTheVideo() {
    let a = UUID()
    var p = VideoProject(assets: [MediaAsset(id: a, kind: .video, path: "x.mov", name: "x", duration: 10)],
                         clips: [Clip(assetID: a, start: 0, end: 4), Clip(assetID: a, start: 5, end: 9, transition: 1)])
    #expect(p.outputStarts == [0, 3])
    #expect(p.videoDuration == 7)
    // 겹친 구간: 들어오는 클립을 고르고, 나가는 클립과 진행을 알려 준다
    let loc = p.locate(atOutput: 3.5)
    #expect(loc?.index == 1 && abs((loc?.sourceTime ?? 0) - 5.5) < 1e-9)
    let tr = p.transition(atOutput: 3.5)
    #expect(tr?.outgoing.index == 0 && abs((tr?.outgoing.sourceTime ?? 0) - 3.5) < 1e-9 && abs((tr?.progress ?? 0) - 0.5) < 1e-9)
    #expect(p.transition(atOutput: 4.2) == nil)
    #expect(p.transition(atOutput: 1) == nil)
    // 짧은 클립에서는 절반까지만 겹친다
    p.clips[1].transition = 2
    p.clips[0].end = 1
    #expect(p.effectiveTransition(at: 1) == 0.5)
    // 나눈 뒤 두 번째 조각은 전환 없이 이어진다
    p.clips[0].end = 4
    p.clips[1].transition = 1
    let didSplit = p.split(atOutput: 5)
    #expect(didSplit)
    #expect(p.clips[2].transition == 0 && p.clips[1].transition == 1)
}

@Test func clipsWithoutTransitionKeepOldTiming() {
    let a = UUID()
    let p = VideoProject(assets: [MediaAsset(id: a, kind: .video, path: "x.mov", name: "x", duration: 10)],
                         clips: [Clip(assetID: a, start: 0, end: 2), Clip(assetID: a, start: 2, end: 6, speed: 2)])
    #expect(p.outputStarts == [0, 2])
    #expect(p.videoDuration == 4)
    #expect(p.locate(atOutput: 2)?.index == 1)
    #expect(p.locate(atOutput: 4)?.index == 1)
    #expect(p.locate(atOutput: 4.1) == nil)
}

// MARK: - 자동 자막

@Test func captionLinesBreakAtSentencesPausesAndLength() {
    let w: [SpokenWord] = [
        .init(text: "Hello", start: 0, end: 0.4), .init(text: " world.", start: 0.45, end: 0.9),
        .init(text: " This", start: 1.0, end: 1.2), .init(text: " is", start: 1.25, end: 1.4),
        .init(text: " after", start: 3.0, end: 3.3), .init(text: " a pause", start: 3.35, end: 3.8),
    ]
    let lines = Captions.lines(from: w)
    #expect(lines.map(\.text) == ["Hello world.", "This is", "after a pause"])
    #expect(lines[0].start == 0 && lines[0].end == 0.9)
    // 길면 끊는다
    let long = (0..<20).map { SpokenWord(text: " word\($0)", start: Double($0) * 0.2, end: Double($0) * 0.2 + 0.15) }
    let longest = Captions.lines(from: long).map(\.text.count).max() ?? 0
    #expect(longest <= Captions.maxChars)
}

@Test func captionsFollowCutsAndSpeed() {
    let a = UUID()
    let p = VideoProject(assets: [MediaAsset(id: a, kind: .video, path: "x.mov", name: "x", duration: 20)],
                         clips: [Clip(assetID: a, start: 0, end: 4), Clip(assetID: a, start: 10, end: 14, speed: 2)])
    let lines = [SpokenWord(text: "first", start: 1, end: 2), SpokenWord(text: "cut away", start: 6, end: 7),
                 SpokenWord(text: "fast", start: 11, end: 13)]
    let o = Captions.overlays(for: lines, asset: a, in: p)
    #expect(o.map(\.text) == ["first", "fast"])
    #expect(o[0].at == 1 && o[0].duration == 1)
    #expect(o[1].at == 4.5 && o[1].duration == 1) // 4 + (11-10)/2, 길이 (13-11)/2
    let allAuto = o.allSatisfy(\.isAutoCaption)
    #expect(allAuto)
}

@Test func oldTextOverlaysDecode() throws {
    let t = try JSONDecoder().decode(TextOverlay.self, from: Data(#"{"id":"22222222-0000-0000-0000-000000000001","text":"hi","at":1,"duration":2,"size":0.05,"color":{"r":1,"g":1,"b":1,"a":1},"position":[0.5,0.5],"boxed":false}"#.utf8))
    #expect(t.text == "hi" && !t.isAutoCaption && !t.boxed)
}

// MARK: - 다시 그리는 커서

@Test func cursorPositionSmoothsButSticksToClicks() {
    // 지그재그로 흔들리는 커서
    let samples = (0..<120).map { i in CursorSample(t: Double(i) / 60, x: 0.5 + (i % 2 == 0 ? 0.01 : -0.01), y: 0.5) }
    let track = CursorTrack(samples: samples, clicks: [CursorSample(t: 1.0, x: 0.51, y: 0.5)])
    let smooth = track.cursorPosition(at: 0.5, smoothing: 1)!
    #expect(abs(smooth.x - 0.5) < 0.003)            // 흔들림이 줄어든다
    let atClick = track.cursorPosition(at: 1.0, smoothing: 1)!
    #expect(abs(atClick.x - 0.51) < 0.0001)         // 클릭 순간은 실제 위치
    #expect(CursorTrack().cursorPosition(at: 1, smoothing: 0.5) == nil)
}

@Test func cursorIsDrawnOnlyForOverlayRecordings() throws {
    let a = UUID()
    var asset = MediaAsset(id: a, kind: .video, path: "r.mov", name: "r", duration: 2, width: 200, height: 100, isRecording: true)
    var p = VideoProject(assets: [asset], clips: [Clip(assetID: a, start: 0, end: 2)])
    let frame = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 200, height: 100))
    let track = CursorTrack(samples: [CursorSample(t: 0, x: 0.5, y: 0.5), CursorSample(t: 2, x: 0.5, y: 0.5)], scale: 1)
    func pixelBelowTip(_ p: VideoProject) -> [UInt8] {
        let img = FrameCompositor.render(outputTime: 1, canvas: CGSize(width: 200, height: 100), project: p,
                                         inputs: FrameInputs(mainFrame: frame, cursors: [a: track]))
        var px = [UInt8](repeating: 0, count: 4)
        // 화살표 끝(가운데)에서 조금 아래·오른쪽: 흰 몸통 (Core Image는 y 위)
        CIContext().render(img, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 104, y: 50 - 12, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return px
    }
    #expect(pixelBelowTip(p)[0] < 30)                // 예전 녹화: 커서를 그리지 않는다 (파란 바탕)
    asset.cursorOverlay = true
    p.assets = [asset]
    #expect(pixelBelowTip(p)[0] > 200)               // 다시 그리는 녹화: 흰 커서
    p.cursor.visible = false
    #expect(pixelBelowTip(p)[0] < 30)                // 숨기기
    let old = try JSONDecoder().decode(VideoProject.self, from: Data(#"{"clips":[]}"#.utf8))
    #expect(old.cursor == CursorStyle())
}

@Test func blurNeedsOnlyTimeAndRectAndDefaultsToMosaic() throws {
    let json = #"{"blurs":[{"at":2,"rect":[[0.1,0.2],[0.3,0.4]]}]}"#
    let p = try JSONDecoder().decode(VideoProject.self, from: Data(json.utf8))
    let b = try #require(p.blurs.first)
    #expect(b.style == .pixelate && b.at == 2 && b.duration == BlurRegion(at: 0).duration)
    #expect(b.rect == CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4) && b.strength == BlurRegion(at: 0).strength)
    let full = BlurRegion(at: 1, duration: 4, rect: CGRect(x: 0, y: 0, width: 1, height: 1), style: .blur, strength: 0.9)
    #expect(try JSONDecoder().decode(BlurRegion.self, from: JSONEncoder().encode(full)) == full)
}

@Test func loopedAudioRepeatsItsRangeToTheLength() {
    var c = AudioClip(assetID: UUID(), start: 2, end: 6, at: 1, fadeIn: 0, fadeOut: 0)
    #expect(c.duration == 4 && c.pieces.count == 1)
    c.loopLength = 10
    #expect(c.duration == 10 && c.outputEnd == 11)
    #expect(c.pieces.map(\.offset) == [0, 4, 8] && c.pieces.map(\.length) == [4, 4, 2] && c.pieces.allSatisfy { $0.sourceStart == 2 })
}

@Test func audioLevelsHoldUntilTheNextChange() {
    var c = AudioClip(assetID: UUID(), start: 0, end: 30, at: 0, fadeIn: 0, fadeOut: 0)
    #expect(c.level(at: 5) == 1)
    c.levels = [AudioLevel(t: 0, volume: 0, ramp: 0), AudioLevel(t: 10, volume: 1, ramp: 2), AudioLevel(t: 20, volume: 0.5, ramp: 0)]
    #expect(c.level(at: 5) == 0 && abs(c.level(at: 11) - 0.5) < 1e-9 && c.level(at: 15) == 1 && c.level(at: 25) == 0.5)
    // 다음 변화가 램프를 끊으면 거기서 닿은 값부터 이어간다
    c.levels = [AudioLevel(t: 0, volume: 0, ramp: 0), AudioLevel(t: 10, volume: 1, ramp: 4), AudioLevel(t: 11, volume: 1, ramp: 0)]
    #expect(abs(c.level(at: 10.999) - 0.25) < 0.001 && c.level(at: 11) == 1)
    // 꺾이는 점을 이으면 같은 값
    c.levels = [AudioLevel(t: 3, volume: 0.2, ramp: 1)]
    c.fadeIn = 1; c.fadeOut = 2
    for p in c.gainPoints { #expect(abs(p.gain - c.gain(at: p.t)) < 1e-9) }
    #expect(c.gainPoints.map(\.t) == [0, 1, 3, 4, 28, 30])
    // 바로 끄면 같은 시각에 앞 값과 뒤 값
    c.fadeIn = 0; c.fadeOut = 0
    c.levels = [AudioLevel(t: 4, volume: 0, ramp: 0)]
    #expect(c.gainPoints.map(\.t) == [0, 4, 4, 30] && c.gainPoints.map(\.gain) == [1, 1, 0, 0])
}

@Test func switchingLevelsInAnyOrderGivesTheSameResult() throws {
    let music = MediaAsset(kind: .audio, path: "/tmp/m.m4a", name: "m", duration: 60, hasAudio: true)
    var a = VideoProject(); a.assets = [music]
    let inserted = a.insertAudio(asset: music.id, at: 5)
    let id = try #require(inserted)
    var b = a
    a.setAudioLevel(id, atOutput: 10, to: 0); a.setAudioLevel(id, atOutput: 30, to: 1)
    b.setAudioLevel(id, atOutput: 30, to: 1); b.setAudioLevel(id, atOutput: 10, to: 0)
    #expect(a.audioClips[0].levels == b.audioClips[0].levels)
    #expect(a.audioClips[0].levels.map(\.t) == [5, 25])
    a.setAudioLevel(id, atOutput: 10, to: 0.5)   // 같은 자리는 바꿔 쓴다
    #expect(a.audioClips[0].levels.count == 2 && a.audioClips[0].levels[0].volume == 0.5)
}

@Test func loopToggleFillsTheVideoAndTrimmingKeepsLevelsInPlace() throws {
    let music = MediaAsset(kind: .audio, path: "/tmp/m.m4a", name: "m", duration: 8, hasAudio: true)
    var p = VideoProject(); p.assets = [music]
    p.texts = [TextOverlay(text: "x", at: 0, duration: 40)]
    let inserted = p.insertAudio(asset: music.id, at: 0)
    let id = try #require(inserted)
    p.setAudioLoop(id, true)
    #expect(p.audioClips[0].duration == 40)
    p.trimAudioEnd(id, to: 50)                       // 되풀이 중엔 원본 끝을 넘어 늘어난다
    #expect(p.audioClips[0].duration == 50 && p.audioClips[0].end == 8)
    p.setAudioLevel(id, atOutput: 20, to: 0)
    p.trimAudioStart(id, to: 2)
    #expect(p.audioClips[0].at == 2 && p.audioClips[0].outputEnd == 50)
    #expect(p.audioClips[0].levels[0].t == 18)       // 출력 시각 20 그대로
    p.setAudioLoop(id, false)
    #expect(p.audioClips[0].duration == 6)
}

@Test func audioClipDecodesOldAndNewFields() throws {
    let asset = UUID()
    let old = try JSONDecoder().decode(AudioClip.self, from: Data(#"{"assetID":"\#(asset)","start":0,"end":5,"at":1}"#.utf8))
    #expect(old.loopLength == nil && old.levels.isEmpty && old.volume == 0.6)
    let json = #"{"assetID":"\#(asset)","start":0,"end":5,"at":1,"loopLength":30,"levels":[{"t":12,"volume":1},{"t":2,"volume":0,"ramp":0}]}"#
    let c = try JSONDecoder().decode(AudioClip.self, from: Data(json.utf8))
    #expect(c.duration == 30 && c.levels.map(\.t) == [2, 12] && c.levels[1].ramp == 1)
    #expect(try JSONDecoder().decode(AudioClip.self, from: JSONEncoder().encode(c)) == c)
}

@Test func sceneFitsItsNarrationAndLaterItemsFollow() throws {
    let rec = MediaAsset(kind: .video, path: "/tmp/r.mov", name: "r", duration: 100, hasAudio: false)
    let img = MediaAsset(kind: .image, path: "/tmp/i.png", name: "i", duration: 0, hasAudio: false)
    let vo1 = MediaAsset(kind: .audio, path: "/tmp/1.m4a", name: "vo1", duration: 15, hasAudio: true)
    let vo2 = MediaAsset(kind: .audio, path: "/tmp/2.m4a", name: "vo2", duration: 4, hasAudio: true)
    var p = VideoProject(); p.assets = [rec, img, vo1, vo2]
    // 장면 1: 영상 10초(2배속으로 5초) + 영상 5초 = 10초, 장면 2: 이미지 3초
    p.clips = [Clip(assetID: rec.id, start: 0, end: 10, speed: 2), Clip(assetID: rec.id, start: 20, end: 25),
               Clip(assetID: img.id, start: 0, end: 3)]
    p.audioClips = [AudioClip(assetID: vo1.id, start: 0, end: 15, at: 0.5), AudioClip(assetID: vo2.id, start: 0, end: 4, at: 10.2)]
    p.texts = [TextOverlay(text: "a", at: 5, duration: 2), TextOverlay(text: "b", at: 11, duration: 1)]
    let n1 = p.audioClips[0].id, n2 = p.audioClips[1].id
    #expect(p.narrationScene(for: n1) == 0...1)

    let r1 = p.fitScene(toNarration: n1, tail: 0.5)
    let fit = try #require(r1)
    #expect(abs(fit.oldLength - 10) < 1e-9 && abs(fit.newLength - 16) < 1e-6 && !fit.limited)
    #expect(abs(p.clips[0].speed - 2 / 1.6) < 1e-6 && abs(p.clips[1].speed - 1 / 1.6) < 1e-6)  // 같은 비율
    #expect(abs(p.outputStarts[2] - 16) < 1e-6)
    #expect(abs(p.texts[0].at - 8) < 1e-6 && abs(p.texts[0].duration - 3.2) < 1e-6)   // 장면 안: 같은 비율
    #expect(abs(p.texts[1].at - 17) < 1e-6 && p.texts[1].duration == 1)               // 장면 뒤: 민다
    #expect(p.audioClips[0].at == 0.5 && abs(p.audioClips[1].at - 16.2) < 1e-6)      // 내레이션 자신은 그대로

    // 장면 2(이미지)는 길이를 바꾼다
    let r2 = p.fitScene(toNarration: n2, tail: 0.3)
    let fit2 = try #require(r2)
    #expect(fit2.clips == 2...2 && abs(p.clips[2].sourceDuration - 4.5) < 1e-6 && p.clips[2].speed == 1)
}

@Test func fitStopsAtTheSpeedLimitsAndMovesMusicLevels() throws {
    let rec = MediaAsset(kind: .video, path: "/tmp/r.mov", name: "r", duration: 100, hasAudio: false)
    let vo = MediaAsset(kind: .audio, path: "/tmp/1.m4a", name: "vo", duration: 100, hasAudio: true)
    let music = MediaAsset(kind: .audio, path: "/tmp/m.m4a", name: "m", duration: 8, hasAudio: true)
    var p = VideoProject(); p.assets = [rec, vo, music]
    p.clips = [Clip(assetID: rec.id, start: 0, end: 4), Clip(assetID: rec.id, start: 10, end: 20)]
    p.audioClips = [AudioClip(assetID: vo.id, start: 0, end: 100, at: 0),
                    AudioClip(assetID: music.id, start: 0, end: 8, at: 0, loopLength: 14, levels: [AudioLevel(t: 2, volume: 0), AudioLevel(t: 6, volume: 1)])]
    // 다음 내레이션이 없으면 영상 끝까지 (되풀이 음악은 내레이션으로 치지 않는다)
    #expect(p.narrationScene(for: p.audioClips[0].id) == 0...1)
    let r = p.fitScene(toNarration: p.audioClips[0].id, tail: 0)
    let fit = try #require(r)
    // 14초를 100초로: 0.25배속(56초)에서 멈춘다
    #expect(fit.limited && p.clips.allSatisfy { $0.speed == 0.25 } && abs(fit.newLength - 56) < 1e-9)
    let m = p.audioClips[1]
    #expect(abs(m.levels[0].t - 8) < 1e-9 && abs(m.levels[1].t - 24) < 1e-9 && abs(m.duration - 56) < 1e-9)
}

// MARK: - 카메라

private func pixel(_ img: CIImage, _ x: CGFloat, _ y: CGFloat) -> [UInt8] {
    var px = [UInt8](repeating: 0, count: 4)
    CIContext().render(img, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    return px
}

@Test func cameraSettingsDecodeWithDefaultsAndOldProjectsHaveNoCamera() throws {
    let old = try JSONDecoder().decode(VideoProject.self, from: Data(#"{"clips":[]}"#.utf8))
    #expect(old.camera == CameraOverlay() && !old.hasCamera)
    let p = try JSONDecoder().decode(VideoProject.self, from: Data(#"{"camera":{"shape":"rounded"}}"#.utf8))
    #expect(p.camera.shape == .rounded && p.camera.visible && p.camera.size == CameraOverlay().size)
    var r = VideoProject.recording(duration: 5, width: 100, height: 100, hasAudio: false)
    r.assets[0].cameraPath = "camera.mov"; r.assets[0].cameraOffset = 0.3; r.camera.mirrored = false
    let back = try JSONDecoder().decode(VideoProject.self, from: JSONEncoder().encode(r))
    #expect(back == r && back.hasCamera)
}

@Test func cameraCornersKeepAMargin() {
    let canvas = CGSize(width: 1600, height: 900)
    let p = CameraOverlay.corner(right: true, bottom: true, size: 0.2, shape: .circle, canvas: canvas)
    // 지름 180, 여백 36 → 가운데 (1600-36-90, 900-36-90)
    #expect(abs(p.x * 1600 - 1474) < 1e-6 && abs(p.y * 900 - 774) < 1e-6)
    let q = CameraOverlay.corner(right: false, bottom: false, size: 0.2, shape: .rounded, canvas: canvas)
    #expect(abs(q.x * 1600 - (36 + 120)) < 1e-6 && abs(q.y * 900 - 126) < 1e-6)
}

@Test func cameraIsDrawnAsACircleWhereItIsPlaced() {
    let size = CGSize(width: 400, height: 200)
    let base = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(origin: .zero, size: size))
    // 왼쪽 반은 빨강, 오른쪽 반은 초록인 카메라 프레임
    let cam = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 24))
        .composited(over: CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 24)))
    // 가운데 (0.5, 0.5), 지름 100
    var overlay = CameraOverlay(position: CGPoint(x: 0.5, y: 0.5), size: 0.5, shape: .circle, mirrored: false)
    var img = FrameCompositor.drawCamera(cam, overlay: overlay, alpha: 1, over: base, canvas: size)
    #expect(pixel(img, 170, 100)[0] > 200)            // 원 안 왼쪽: 빨강
    #expect(pixel(img, 230, 100)[1] > 200)            // 원 안 오른쪽: 초록
    #expect(pixel(img, 160, 145)[2] > 200)            // 원 밖 귀퉁이: 바탕 파랑 (사각형이면 가려졌을 자리)
    overlay.mirrored = true
    img = FrameCompositor.drawCamera(cam, overlay: overlay, alpha: 1, over: base, canvas: size)
    #expect(pixel(img, 170, 100)[1] > 200 && pixel(img, 230, 100)[0] > 200)   // 뒤집으면 바뀐다
}

@Test func cameraShowsOnlyOnClipsOfACameraRecording() {
    var p = VideoProject.recording(duration: 5, width: 400, height: 200, hasAudio: false)
    p.camera = CameraOverlay(position: CGPoint(x: 0.5, y: 0.5), size: 0.5, mirrored: false)
    let screen = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 400, height: 200))
    let cam = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 48))
    let inputs = FrameInputs(trackFrames: [screen], cameraFrames: [cam])
    let size = CGSize(width: 400, height: 200)
    #expect(pixel(FrameCompositor.render(outputTime: 1, canvas: size, project: p, inputs: inputs), 200, 100)[2] > 200) // 카메라 파일 없음
    p.assets[0].cameraPath = "camera.mov"
    #expect(pixel(FrameCompositor.render(outputTime: 1, canvas: size, project: p, inputs: inputs), 200, 100)[0] > 200)
    p.camera.visible = false
    #expect(pixel(FrameCompositor.render(outputTime: 1, canvas: size, project: p, inputs: inputs), 200, 100)[2] > 200)
}

// MARK: - 단계 가이드

@Test func stepGuideFollowsTheEditAndMergesDoubleClicks() {
    var p = recording()
    _ = p.split(atOutput: 3); _ = p.split(atOutput: 5)
    p.deleteClip(p.clips[1].id)                       // 원본 3~5초를 잘라 냄
    let track = CursorTrack(clicks: [
        CursorSample(t: 1, x: 0.2, y: 0.3, target: ClickTarget(app: "TextEdit", role: "button", title: "Save")),
        CursorSample(t: 1.2, x: 0.205, y: 0.3),        // 두 번 클릭
        CursorSample(t: 4, x: 0.5, y: 0.5),            // 잘라 낸 구간
        CursorSample(t: 6, x: 1.4, y: 0.5),            // 녹화 영역 밖
        CursorSample(t: 7, x: 0.8, y: 0.9),
    ])
    let steps = StepGuide.steps(project: p, cursors: [VideoProject.recordingAssetID: track])
    #expect(steps.map(\.number) == [1, 2])
    #expect(steps[0].target?.title == "Save")
    #expect(abs(steps[1].outputTime - 5) < 1e-9)       // 원본 7초 → 출력 5초
}

@Test func stepGuideDescribesClicks() {
    let save = ClickTarget(app: "TextEdit", role: "버튼", title: "저장")
    #expect(StepGuide.describe(save, korean: true) == "TextEdit에서 “저장” 버튼 클릭")
    #expect(StepGuide.describe(ClickTarget(app: "TextEdit", role: "Button", title: "Save"), korean: false) == "In TextEdit, click the “Save” button")
    #expect(StepGuide.describe(ClickTarget(app: "Finder", secondary: true), korean: true) == "Finder에서 표시한 곳 오른쪽 클릭")
    #expect(StepGuide.describe(nil, korean: false) == "Click the marked spot")
}

@Test func stepGuidePointFollowsZoom() {
    // 캔버스 100,50에 200x100으로 놓였고, 오른쪽 아래 1/4을 2배로 확대한 화면
    let p = StepGuide.canvasPoint(CGPoint(x: 0.75, y: 0.75), rect: CGRect(x: 100, y: 50, width: 200, height: 100),
                                  window: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
    #expect(p == CGPoint(x: 200, y: 100))
}
