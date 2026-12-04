import CoreGraphics
import CoreText
import Foundation

/// 오버레이 화면과 최종 이미지가 같은 함수로 주석을 그린다. 그래서 화면에 보인 그대로 저장된다.
/// 모든 함수는 "y가 아래로 커지는" 컨텍스트를 전제로 한다.
public enum Renderer {
    // MARK: - 이미지

    /// y 아래 컨텍스트에서 이미지를 뒤집히지 않게 그린다
    public static func drawUpright(_ image: CGImage, in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: 0, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: rect.minX, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }

    /// 원본의 픽셀 영역을 블록 단위로 뭉갠 작은 이미지. 크게 늘려 그리면 모자이크가 된다.
    public static func pixelated(_ base: CGImage, pixelRect: CGRect, block: Int) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: base.width, height: base.height)
        let area = pixelRect.integral.intersection(bounds)
        guard !area.isEmpty, let crop = base.cropping(to: area) else { return nil }
        let w = max(1, crop.width / max(1, block))
        let h = max(1, crop.height / max(1, block))
        guard let small = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        small.interpolationQuality = .medium
        small.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
        return small.makeImage()
    }

    // MARK: - 주석

    /// 주석 하나를 그린다. 모자이크는 원본 이미지(base)와 배율이 있어야 한다.
    public static func draw(_ a: Annotation, ctx: CGContext, base: CGImage?, baseScale: CGFloat) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setStrokeColor(a.color.cgColor)
        ctx.setFillColor(a.color.cgColor)
        ctx.setLineWidth(a.lineWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        switch a.shape {
        case .rectangle(let r):
            ctx.stroke(r)
        case .ellipse(let r):
            ctx.strokeEllipse(in: r)
        case .line(let p, let q):
            ctx.move(to: p)
            ctx.addLine(to: q)
            ctx.strokePath()
        case .arrow(let p, let q):
            drawArrow(from: p, to: q, width: a.lineWidth, ctx: ctx)
        case .pen(let points):
            ctx.addPath(smoothPath(points))
            ctx.strokePath()
        case .mosaic(let r):
            guard let base else { return }
            let block = max(2, Int((a.mosaicBlock * baseScale).rounded()))
            guard let small = pixelated(base, pixelRect: Geometry.pixelRect(r, scale: baseScale), block: block) else { return }
            ctx.interpolationQuality = .none
            drawUpright(small, in: r, ctx: ctx)
        case .text(let s, let origin):
            drawText(s, origin: origin, color: a.color, fontSize: a.fontSize, fontName: a.fontName, ctx: ctx)
        }
    }

    /// 펜 점들을 부드럽게 잇는다: 이웃한 점의 가운데를 지나는 2차 곡선 (손떨림 각이 덜 보이게)
    public static func smoothPath(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 2 else {
            for q in points.dropFirst() { path.addLine(to: q) }
            if points.count == 1 { path.addLine(to: first) } // 점 하나도 둥근 점으로 보이게
            return path
        }
        for i in 1..<(points.count - 1) {
            let mid = CGPoint(x: (points[i].x + points[i + 1].x) / 2, y: (points[i].y + points[i + 1].y) / 2)
            path.addQuadCurve(to: mid, control: points[i])
        }
        path.addLine(to: points[points.count - 1])
        return path
    }

    static func drawArrow(from p: CGPoint, to q: CGPoint, width: CGFloat, ctx: CGContext) {
        let angle = atan2(q.y - p.y, q.x - p.x)
        let length = hypot(q.x - p.x, q.y - p.y)
        let head = min(max(14, width * 5), length * 0.6)
        let spread = CGFloat.pi / 7
        // 몸통은 머리 안쪽까지만 그려서 끝이 뭉툭해지지 않게 한다
        let shaftEnd = CGPoint(x: q.x - cos(angle) * head * 0.6, y: q.y - sin(angle) * head * 0.6)
        ctx.move(to: p)
        ctx.addLine(to: shaftEnd)
        ctx.strokePath()

        let left = CGPoint(x: q.x - cos(angle - spread) * head, y: q.y - sin(angle - spread) * head)
        let right = CGPoint(x: q.x - cos(angle + spread) * head, y: q.y - sin(angle + spread) * head)
        ctx.move(to: q)
        ctx.addLine(to: left)
        ctx.addLine(to: right)
        ctx.closePath()
        ctx.fillPath()
    }

    // MARK: - 텍스트

    /// name이 nil이거나 없는 서체면 시스템 서체(굵게)
    public static func font(size: CGFloat, name: String? = nil) -> CTFont {
        if let name {
            let f = CTFontCreateWithName(name as CFString, size, nil)
            // 없는 이름을 주면 CoreText가 다른 서체로 바꿔 주므로, 실제로 그 서체인지 확인한다
            if (CTFontCopyPostScriptName(f) as String) == name { return f }
        }
        let base = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        return CTFontCreateCopyWithSymbolicTraits(base, size, nil, .traitBold, .traitBold) ?? base
    }

    /// 줄 높이 (오버레이의 입력 칸 크기와 맞추는 데도 쓴다)
    public static func lineHeight(fontSize: CGFloat, fontName: String? = nil) -> CGFloat {
        let f = font(size: fontSize, name: fontName)
        return ceil(CTFontGetAscent(f) + CTFontGetDescent(f) + CTFontGetLeading(f))
    }

    /// 텍스트가 차지하는 사각형 (origin은 글자 상자의 왼쪽 위, y 아래)
    public static func textBounds(_ string: String, origin: CGPoint, fontSize: CGFloat, fontName: String? = nil) -> CGRect {
        let f = font(size: fontSize, name: fontName)
        let attributes: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): f]
        let lines = string.components(separatedBy: "\n")
        var width: CGFloat = 0
        for line in lines {
            let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attributes) as CFAttributedString)
            width = max(width, CGFloat(CTLineGetTypographicBounds(ctLine, nil, nil, nil)))
        }
        return CGRect(x: origin.x, y: origin.y, width: ceil(width), height: lineHeight(fontSize: fontSize, fontName: fontName) * CGFloat(lines.count))
    }

    public static func drawText(_ string: String, origin: CGPoint, color: RGBA, fontSize: CGFloat, fontName: String? = nil, ctx: CGContext) {
        let f = font(size: fontSize, name: fontName)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): f,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
        ]
        let ascent = CTFontGetAscent(f)
        let step = lineHeight(fontSize: fontSize, fontName: fontName)

        ctx.saveGState()
        // y 아래 컨텍스트에서 글자가 뒤집히지 않도록 글자 행렬만 다시 뒤집는다
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        var y = origin.y
        for line in string.components(separatedBy: "\n") {
            let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attributes) as CFAttributedString)
            ctx.textPosition = CGPoint(x: origin.x, y: y + ascent)
            CTLineDraw(ctLine, ctx)
            y += step
        }
        ctx.restoreGState()
    }

    // MARK: - 창 합성

    /// 디스플레이 캡처 위에 따로 찍은 창 이미지를 덮는다. 창 위를 가리던 다른 창이 사라진다.
    /// 창 영역은 먼저 투명하게 비워서, 창의 둥근 모서리 밖은 투명으로 남는다.
    /// - windowFrame: 창 테두리, 디스플레이 로컬 포인트 (화면 밖으로 나간 부분은 잘린다)
    public static func composite(base: CGImage, window: CGImage, windowFrame: CGRect, scale: CGFloat) -> CGImage? {
        let w = base.width, h = base.height
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(base, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        let px = Geometry.pixelRect(windowFrame, scale: scale)
        ctx.clear(px)
        ctx.interpolationQuality = .high
        drawUpright(window, in: px, ctx: ctx)
        return ctx.makeImage()
    }

    // MARK: - 최종 이미지

    /// 선택 영역을 픽셀 그대로 잘라 주석을 얹은 이미지
    /// - base: 디스플레이 전체 캡처 (픽셀)
    /// - scale: 디스플레이 배율 (Retina 2)
    /// - selection: 디스플레이 로컬 포인트
    public static func export(base: CGImage, scale: CGFloat, selection: CGRect, annotations: [Annotation]) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: base.width, height: base.height)
        let px = Geometry.pixelRect(selection, scale: scale).intersection(bounds)
        guard !px.isEmpty, let crop = base.cropping(to: px) else { return nil }
        let w = crop.width, h = crop.height
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))

        // 여기부터 y 아래 포인트 좌표로 바꿔 주석을 화면과 같은 좌표로 그린다
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -px.minX / scale, y: -px.minY / scale)
        for a in annotations {
            draw(a, ctx: ctx, base: base, baseScale: scale)
        }
        return ctx.makeImage()
    }
}
