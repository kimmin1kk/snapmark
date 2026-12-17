import AVFoundation
import AppKit
import SnapmarkCore
import UniformTypeIdentifiers

/// 단계 가이드 내보내기: 편집한 영상에서 클릭마다 그 순간의 화면을 뽑아 누른 곳에 번호 표시를 하고,
/// 설명 초안과 함께 Markdown(guide.md + 이미지)과 PDF(guide.pdf)로 쓴다.
/// 설명은 녹화할 때 기록한 앱과 화면 요소 이름으로 만든 초안이라 Markdown에서 고쳐 쓰면 된다.
///   Snapmark --step-guide <편집 폴더> [--out <폴더>]
@available(macOS 26.0, *)
@MainActor
enum StepGuideExport {
    struct Result {
        let folder: URL
        let pdf: URL
        let steps: Int
    }

    enum Failure: LocalizedError {
        case noClicks
        var errorDescription: String? {
            L("편집한 영상에 녹화 중 클릭이 없습니다.", "There are no recorded clicks in the edited video.")
        }
    }

    static func export(project: VideoProject, folder: URL, title: String, to out: URL,
                       status: (String) -> Void = { _ in }) async throws -> Result {
        let cursors = MediaLoader.cursors(for: project, folder: folder)
        let steps = StepGuide.steps(project: project, cursors: cursors)
        guard !steps.isEmpty else { throw Failure.noClicks }
        let fm = FileManager.default
        try? fm.removeItem(at: out)
        try fm.createDirectory(at: out.appendingPathComponent("images"), withIntermediateDirectories: true)

        let settings = RenderSettings(project: project, images: MediaLoader.images(for: project, folder: folder), cursors: cursors)
        let built = try await CompositionBuilder.build(project: project, folder: folder, settings: settings)
        let generator = AVAssetImageGenerator(asset: built.composition)
        generator.videoComposition = built.videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        let korean = AppLanguage.isKorean
        var pages: [(text: String, image: CGImage)] = []
        var entries: [(text: String, image: String)] = []
        for step in steps {
            status(L("단계 \(step.number)/\(steps.count) 만드는 중…", "Making step \(step.number) of \(steps.count)…"))
            // 누르기 바로 전 화면 (누른 뒤 바뀐 화면이 아니라 무엇을 눌렀는지 보이게)
            let t = max(0, step.outputTime - 0.03)
            let frame = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
            let marked = mark(frame, step: step, at: t, canvas: built.renderSize, project: project, cursors: cursors) ?? frame
            let name = String(format: "images/%02d.png", step.number)
            try writePNG(marked, to: out.appendingPathComponent(name))
            let text = StepGuide.describe(step.target, korean: korean)
            pages.append((text, marked))
            entries.append((text, name))
        }
        try StepGuide.markdown(title: title, steps: entries, korean: korean)
            .write(to: out.appendingPathComponent("guide.md"), atomically: true, encoding: .utf8)
        let pdf = out.appendingPathComponent("guide.pdf")
        try writePDF(title: title, pages: pages, to: pdf)
        return Result(folder: out, pdf: pdf, steps: steps.count)
    }

    /// 누른 곳에 빨간 고리와 단계 번호를 그린다
    private static func mark(_ image: CGImage, step: GuideStep, at t: Double, canvas: CGSize,
                             project: VideoProject, cursors: [UUID: CursorTrack]) -> CGImage? {
        guard let geo = FrameCompositor.contentGeometry(outputTime: t, canvas: canvas, project: project, cursors: cursors) else { return nil }
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let scale = w / max(canvas.width, 1)
        let p = StepGuide.canvasPoint(step.point, rect: geo.rect, window: geo.window)
        let center = CGPoint(x: p.x * scale, y: h - p.y * scale)   // CG는 아래가 원점
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let r = max(14, min(w, h) * 0.028)
        let red = CGColor(srgbRed: 0.93, green: 0.2, blue: 0.2, alpha: 1)
        ctx.setFillColor(red.copy(alpha: 0.18)!)
        ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(red)
        ctx.setLineWidth(max(3, r * 0.18))
        ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        // 번호 배지: 고리 오른쪽 위, 화면 밖으로 나가면 안쪽으로
        let b = r * 0.75
        var bc = CGPoint(x: center.x + r * 0.9, y: center.y + r * 0.9)
        bc.x = min(max(bc.x, b), w - b); bc.y = min(max(bc.y, b), h - b)
        ctx.setFillColor(red)
        ctx.fillEllipse(in: CGRect(x: bc.x - b, y: bc.y - b, width: b * 2, height: b * 2))
        let label = NSAttributedString(string: "\(step.number)", attributes: [
            .font: NSFont.systemFont(ofSize: b * 1.05, weight: .bold), .foregroundColor: NSColor.white,
        ])
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        let size = label.size()
        label.draw(at: CGPoint(x: bc.x - size.width / 2, y: bc.y - size.height / 2))
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    private static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }

    /// A4 가로 한 쪽에 한 단계: 위에 번호와 설명, 아래에 화면
    private static func writePDF(title: String, pages: [(text: String, image: CGImage)], to url: URL) throws {
        var box = CGRect(x: 0, y: 0, width: 842, height: 595)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "Snapmark"] as CFDictionary)
        else { throw CocoaError(.fileWriteUnknown) }
        let margin: CGFloat = 36
        for (i, page) in pages.enumerated() {
            ctx.beginPDFPage(nil)
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.fill(box)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            var top = box.height - margin
            if i == 0 {
                let head = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 20, weight: .bold), .foregroundColor: NSColor.black])
                let hs = head.boundingRect(with: CGSize(width: box.width - margin * 2, height: 60), options: [.usesLineFragmentOrigin])
                head.draw(with: CGRect(x: margin, y: top - hs.height, width: box.width - margin * 2, height: hs.height), options: [.usesLineFragmentOrigin])
                top -= hs.height + 10
            }
            let line = NSAttributedString(string: "\(i + 1). \(page.text)", attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .semibold), .foregroundColor: NSColor.black])
            let ls = line.boundingRect(with: CGSize(width: box.width - margin * 2, height: 80), options: [.usesLineFragmentOrigin])
            line.draw(with: CGRect(x: margin, y: top - ls.height, width: box.width - margin * 2, height: ls.height), options: [.usesLineFragmentOrigin])
            top -= ls.height + 12
            let area = CGRect(x: margin, y: margin, width: box.width - margin * 2, height: top - margin)
            let fit = FrameCompositor.aspectFit(CGSize(width: page.image.width, height: page.image.height), in: area)
            let placed = CGRect(x: fit.minX, y: area.maxY - fit.height, width: fit.width, height: fit.height)   // 위쪽에 붙인다
            ctx.interpolationQuality = .high
            ctx.draw(page.image, in: placed)
            ctx.setStrokeColor(CGColor(gray: 0.8, alpha: 1))
            ctx.setLineWidth(0.5)
            ctx.stroke(placed)
            NSGraphicsContext.restoreGraphicsState()
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    /// 명령줄: Snapmark --step-guide <편집 폴더> [--out <폴더>]
    static func run(args: [String]) async -> Int32 {
        guard let i = args.firstIndex(of: "--step-guide"), i + 1 < args.count else { return 1 }
        let folder = URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath, isDirectory: true)
        guard let loaded = RecordingStore.load(VideoProject.self, from: RecordingStore.projectURL(in: folder)) else {
            print("could not read \(RecordingStore.projectURL(in: folder).path)")
            return 1
        }
        let project = await MediaLoader.fillMissingInfo(loaded, folder: folder)
        let out = args.firstIndex(of: "--out").flatMap { $0 + 1 < args.count ? URL(fileURLWithPath: (args[$0 + 1] as NSString).expandingTildeInPath, isDirectory: true) : nil }
            ?? folder.deletingLastPathComponent().appendingPathComponent("\(folder.lastPathComponent) step guide", isDirectory: true)
        do {
            let r = try await export(project: project, folder: folder, title: folder.lastPathComponent, to: out) { print($0) }
            print("step guide \(r.folder.path) (\(r.steps) steps)")
            return 0
        } catch {
            print("step guide failed: \(error.localizedDescription)")
            return 1
        }
    }
}
