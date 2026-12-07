import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreText
import Foundation

/// 프레임 한 장을 그릴 때 필요한 재료
public struct FrameInputs {
    /// 영상 트랙의 지금 프레임 (이미지 클립이거나 영상이 끝났으면 nil). trackFrames가 비었을 때 쓴다
    public var mainFrame: CIImage?
    /// 영상 트랙 A/B의 지금 프레임. 클립은 번갈아 A, B에 놓여서 전환 중에는 두 프레임이 같이 온다
    public var trackFrames: [CIImage?]
    /// 이미지 미디어
    public var images: [UUID: CIImage]
    /// 녹화별 커서 기록 (자동 확대·커서 따라가기)
    public var cursors: [UUID: CursorTrack]
    /// 카메라 트랙 A/B의 지금 프레임 (영상 트랙과 같은 순서로 번갈아 놓인다)
    public var cameraFrames: [CIImage?]

    public init(mainFrame: CIImage? = nil, trackFrames: [CIImage?] = [], images: [UUID: CIImage] = [:], cursors: [UUID: CursorTrack] = [:],
                cameraFrames: [CIImage?] = []) {
        self.mainFrame = mainFrame; self.trackFrames = trackFrames; self.images = images; self.cursors = cursors
        self.cameraFrames = cameraFrames
    }

    /// i번째 클립의 카메라 프레임
    func camera(forClip i: Int) -> CIImage? {
        guard !cameraFrames.isEmpty else { return nil }
        return cameraFrames[i % cameraFrames.count]
    }

    /// i번째 클립의 영상 프레임 (그 트랙이 비었으면 다른 트랙: 반올림으로 경계가 한 칸 어긋날 때)
    func frame(forClip i: Int) -> CIImage? {
        guard !trackFrames.isEmpty else { return mainFrame }
        let n = trackFrames.count
        return trackFrames[i % n] ?? trackFrames[(i + 1) % n]
    }
}

/// 결과 영상의 프레임 한 장을 그린다: 영상·이미지 클립, 전환, 확대, 페이드, 배경·여백·모서리·그림자, 텍스트.
/// 미리보기와 내보내기가 같은 함수를 써서, 본 그대로 저장된다.
/// Core Image 좌표는 y가 위로 커진다 (위치·확대 중심은 y가 아래로 커지므로 여기서 뒤집는다)
public enum FrameCompositor {
    public static let textFade = 0.2

    /// 클립 한 장을 캔버스에 놓은 모습 (그림자와 내용, 페이드)
    struct Layer {
        var shadow: CIImage?
        var content: CIImage
        var alpha: Double
    }

    public static func render(outputTime t: Double, canvas size: CGSize, project: VideoProject, inputs: FrameInputs) -> CIImage {
        let canvas = CGRect(origin: .zero, size: size)
        var result = background(project.look.background, canvas: canvas)

        if let loc = project.locate(atOutput: t) {
            // 전환 중이면 나가는 클립을 먼저 그리고, 들어오는 클립을 진행만큼 겹친다
            let transition = project.transition(atOutput: t)
            if let transition, let out = layer(transition.outgoing, t: t, canvas: canvas, project: project, inputs: inputs) {
                result = composite(out, mix: 1, over: result)
            }
            if let current = layer(loc, t: t, canvas: canvas, project: project, inputs: inputs) {
                result = composite(current, mix: transition?.progress ?? 1, over: result)
            }
            // 5.5 카메라 창 (확대와 상관없이 제자리)
            if project.camera.visible, let frame = inputs.camera(forClip: loc.index),
               project.asset(loc.clip.assetID)?.cameraPath != nil {
                let local = t - loc.outputStart
                var alpha = transition?.progress ?? 1
                if loc.clip.fadeIn > 0.01 { alpha = min(alpha, local / loc.clip.fadeIn) }
                if loc.clip.fadeOut > 0.01 { alpha = min(alpha, (loc.clip.outputDuration - local) / loc.clip.fadeOut) }
                result = drawCamera(frame, overlay: project.camera, alpha: min(max(alpha, 0), 1), over: result, canvas: size)
            }
        }

        // 6. 텍스트 (나중에 넣은 것이 위)
        for overlay in project.texts(atOutput: t) {
            guard let image = textImage(overlay, canvas: size) else { continue }
            let local = t - overlay.at
            let a = min(1, local / textFade, (overlay.duration - local) / textFade)
            result = fade(image, max(0, a)).composited(over: result)
        }
        return result.cropped(to: canvas)
    }

    private static func composite(_ layer: Layer, mix: Double, over base: CIImage) -> CIImage {
        let a = layer.alpha * mix
        var result = base
        if let shadow = layer.shadow { result = fade(shadow, a).composited(over: result) }
        return fade(layer.content, a).composited(over: result)
    }

    /// 한 클립의 지금 모습: 모자이크 → 클릭 표시 → 확대 → 자리 → 모서리 → 페이드·그림자
    static func layer(_ loc: ClipLocation, t: Double, canvas: CGRect, project: VideoProject, inputs: FrameInputs) -> Layer? {
        guard let asset = project.asset(loc.clip.assetID),
              let raw = asset.kind == .image ? inputs.images[asset.id] : inputs.frame(forClip: loc.index) else { return nil }
        var content = raw.transformed(by: CGAffineTransform(translationX: -raw.extent.minX, y: -raw.extent.minY))
        let contentSize = content.extent.size

        // 0. 모자이크·흐림 (영상 내용에 먼저 입혀서 확대해도 가린 곳을 따라간다)
        for region in project.blurs(atOutput: t) {
            content = applyBlur(region, to: content, size: contentSize)
        }

        // 0.5 클릭 표시 (영상 내용 위에 그려서 확대하면 같이 커지고 따라간다)
        if let clicks = inputs.cursors[asset.id]?.clicks {
            for r in project.clickEffect.ripples(atSource: loc.sourceTime, clicks: clicks) {
                content = drawRipple(at: r.point, progress: r.progress, effect: project.clickEffect, over: content, size: contentSize)
            }
        }

        // 0.7 다시 그리는 커서 (커서를 따로 기록한 녹화만). 확대 전에 그려서 확대하면 같이 커진다
        if asset.cursorOverlay == true, project.cursor.visible, let track = inputs.cursors[asset.id],
           let p = track.cursorPosition(at: loc.sourceTime, smoothing: project.cursor.smoothing),
           (-0.02...1.02).contains(p.x), (-0.02...1.02).contains(p.y) {
            // 클릭한 직후 0.2초 동안 살짝 눌린다
            let since = track.clicks.last(where: { $0.t <= loc.sourceTime }).map { loc.sourceTime - $0.t } ?? .infinity
            let press = since < 0.2 ? 0.85 + 0.15 * since / 0.2 : 1
            content = drawCursor(at: p, height: 22 * (track.scale ?? 2) * project.cursor.size * press, over: content, size: contentSize)
        }

        // 1. 확대 (그 미디어의 확대 구간만)
        let zooms = project.zooms.filter { $0.assetID == asset.id }
        let zoom = Zoom.state(atSource: loc.sourceTime, zooms: zooms, cursor: inputs.cursors[asset.id])
        let zoomed = applyZoom(content, size: contentSize, zoom: zoom)

        // 2. 자리: 여백을 빼고 비율 맞춰 가운데
        let look = project.look
        let minSide = min(canvas.width, canvas.height)
        let inset = look.isPlain ? canvas : canvas.insetBy(dx: look.padding * minSide, dy: look.padding * minSide)
        let rect = aspectFit(contentSize, in: inset)
        let placed = zoomed
            .transformed(by: CGAffineTransform(scaleX: rect.width / contentSize.width, y: rect.height / contentSize.height))
            .transformed(by: CGAffineTransform(translationX: rect.minX, y: rect.minY))

        // 3. 둥근 모서리
        let radius = look.isPlain ? 0 : look.cornerRadius * minSide
        var shaped = placed.cropped(to: rect)
        if radius > 0.5 {
            shaped = placed.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: CIImage(color: CIColor.clear).cropped(to: canvas),
                kCIInputMaskImageKey: roundedRect(rect, radius: radius, color: CIColor.white),
            ])
        }

        // 4. 클립 페이드
        let local = t - loc.outputStart
        let duration = loc.clip.outputDuration
        var alpha = 1.0
        if loc.clip.fadeIn > 0.01 { alpha = min(alpha, local / loc.clip.fadeIn) }
        if loc.clip.fadeOut > 0.01 { alpha = min(alpha, (duration - local) / loc.clip.fadeOut) }
        alpha = min(max(alpha, 0), 1)

        // 5. 그림자
        var shadow: CIImage?
        if !look.isPlain, look.shadow > 0.01 {
            let offset = 0.012 * minSide
            shadow = roundedRect(rect.offsetBy(dx: 0, dy: -offset), radius: radius,
                                 color: CIColor(red: 0, green: 0, blue: 0, alpha: 0.55 * look.shadow))
                .applyingGaussianBlur(sigma: 0.025 * minSide * look.shadow)
        }
        return Layer(shadow: shadow, content: shaped, alpha: alpha)
    }

    // MARK: - 조각

    /// 카메라 프레임을 가운데로 꽉 채워 자르고(뒤집기), 원이나 둥근 사각형 창으로 얹는다. 흰 테두리와 옅은 그림자
    static func drawCamera(_ frame: CIImage, overlay: CameraOverlay, alpha: Double, over base: CIImage, canvas: CGSize) -> CIImage {
        let short = min(canvas.width, canvas.height)
        let h = min(max(overlay.size, CameraOverlay.sizeRange.lowerBound), CameraOverlay.sizeRange.upperBound) * short
        let w = overlay.shape == .rounded ? h * 4 / 3 : h
        let rect = CGRect(x: overlay.position.x * canvas.width - w / 2, y: (1 - overlay.position.y) * canvas.height - h / 2, width: w, height: h)
        var img = frame.transformed(by: CGAffineTransform(translationX: -frame.extent.minX, y: -frame.extent.minY))
        let src = img.extent.size
        guard src.width > 0, src.height > 0 else { return base }
        if overlay.mirrored {
            img = img.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -src.width, y: 0))
        }
        // 꽉 채우기 (넘치는 쪽을 자른다)
        let scale = max(w / src.width, h / src.height)
        img = img.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        img = img.transformed(by: CGAffineTransform(translationX: rect.midX - src.width * scale / 2, y: rect.midY - src.height * scale / 2))
        let radius = overlay.shape == .circle ? h / 2 : h * 0.12
        let border = max(2, short * 0.004)
        let masked = img.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage(color: CIColor.clear).cropped(to: rect),
            kCIInputMaskImageKey: roundedRect(rect, radius: radius, color: CIColor.white),
        ]).cropped(to: rect)
        let ring = roundedRect(rect.insetBy(dx: -border, dy: -border), radius: radius + border, color: CIColor(red: 1, green: 1, blue: 1, alpha: 0.9))
        let shadow = roundedRect(rect.offsetBy(dx: 0, dy: -short * 0.008), radius: radius, color: CIColor(red: 0, green: 0, blue: 0, alpha: 0.45))
            .applyingGaussianBlur(sigma: short * 0.012)
        let bubble = masked.composited(over: ring).composited(over: shadow)
        return fade(bubble, alpha).composited(over: base)
    }

    /// 다시 그리는 커서 그림. 앱이 macOS 시스템 화살표(NSCursor.arrow)로 채운다. 없으면 직접 그린 화살표
    public struct CursorSprite: @unchecked Sendable {
        public var image: CGImage
        /// 화살표 끝 (그림 안 비율, y 아래)
        public var hotSpot: CGPoint
        /// 그림 높이 ÷ 화살표 높이 (그림자·여백만큼 그림이 더 크다)
        public var heightPerArrow: Double
        public init(image: CGImage, hotSpot: CGPoint, heightPerArrow: Double) {
            self.image = image; self.hotSpot = hotSpot; self.heightPerArrow = heightPerArrow
        }
    }
    private static let spriteLock = NSLock()
    nonisolated(unsafe) private static var _cursorSprite: CursorSprite?
    public static var cursorSprite: CursorSprite? {
        get { spriteLock.lock(); defer { spriteLock.unlock() }; return _cursorSprite }
        set { spriteLock.lock(); _cursorSprite = newValue; spriteLock.unlock() }
    }

    /// 커서를 point(화살표 끝, y 아래 비율)에 height(화살표 높이, 픽셀)로 그린다.
    /// 시스템 화살표 그림이 있으면 그것을, 없으면 비슷하게 직접 그린 화살표를
    static func drawCursor(at point: CGPoint, height: Double, over img: CIImage, size: CGSize) -> CIImage {
        if let sprite = cursorSprite {
            let w = Double(sprite.image.width), hImg = Double(sprite.image.height)
            let scale = max(8, height) * sprite.heightPerArrow / hImg
            let tip = CGPoint(x: sprite.hotSpot.x * w * scale, y: (1 - sprite.hotSpot.y) * hImg * scale)
            let x = point.x * size.width - tip.x
            let y = (1 - point.y) * size.height - tip.y
            return CIImage(cgImage: sprite.image)
                .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                .transformed(by: CGAffineTransform(translationX: x, y: y))
                .composited(over: img).cropped(to: img.extent)
        }
        let h = max(8, height)
        let pad = h * 0.25
        let w = Int(h * 0.75 + pad * 2), hh = Int(h + pad * 2)
        guard let ctx = CGContext(data: nil, width: w, height: hh, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        // 화살표 모양 (단위: 높이 1, y 아래). CGContext는 y 위라 뒤집어 그린다
        let shape: [(Double, Double)] = [(0, 0), (0, 0.82), (0.21, 0.63), (0.36, 0.97), (0.5, 0.91), (0.35, 0.58), (0.62, 0.58)]
        let path = CGMutablePath()
        for (i, (x, y)) in shape.enumerated() {
            let q = CGPoint(x: pad + x * h, y: Double(hh) - pad - y * h)
            if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        path.closeSubpath()
        ctx.setShadow(offset: CGSize(width: 0, height: -h * 0.04), blur: h * 0.12, color: CGColor(gray: 0, alpha: 0.45))
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.addPath(path)
        ctx.setLineWidth(h * 0.09)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 1))
        ctx.drawPath(using: .fillStroke)
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.addPath(path)
        ctx.fillPath()
        // 흰 몸통 위에 검은 테두리를 한 번 더 (가는 선)
        ctx.addPath(path)
        ctx.setLineWidth(h * 0.045)
        ctx.strokePath()
        guard let cg = ctx.makeImage() else { return img }
        // 화살표 끝(pad, 위쪽 pad)이 point에 오게 놓는다 (Core Image는 y 위)
        let x = point.x * size.width - pad
        let y = (1 - point.y) * size.height - (Double(hh) - pad)
        return CIImage(cgImage: cg).transformed(by: CGAffineTransform(translationX: x, y: y))
            .composited(over: img).cropped(to: img.extent)
    }

    /// 클릭 파동 하나: 퍼지며 옅어지는 고리 + 가운데 옅은 점
    static func drawRipple(at point: CGPoint, progress p: Double, effect: ClickEffect, over img: CIImage, size: CGSize) -> CIImage {
        let maxR = max(4, effect.size * min(size.width, size.height))
        let eased = 1 - pow(1 - p, 3)
        let radius = maxR * (0.3 + 0.7 * eased)
        let width = max(1.5, maxR * 0.16 * (1 - 0.5 * p))
        let alpha = 0.9 * pow(1 - p, 1.5)
        let side = Int((maxR + width) * 2 + 4)
        guard side > 0, let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        let c = CGFloat(side) / 2
        let rgba = effect.color
        ctx.setFillColor(CGColor(srgbRed: rgba.r, green: rgba.g, blue: rgba.b, alpha: 0.35 * (1 - p)))
        let dot = maxR * 0.3
        ctx.fillEllipse(in: CGRect(x: c - dot, y: c - dot, width: dot * 2, height: dot * 2))
        let ring = CGRect(x: c - radius, y: c - radius, width: radius * 2, height: radius * 2)
        // 밝은 바탕에서도 보이게 고리 밑에 옅은 어두운 테두리
        ctx.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.3 * alpha))
        ctx.setLineWidth(width + 2)
        ctx.strokeEllipse(in: ring)
        ctx.setStrokeColor(CGColor(srgbRed: rgba.r, green: rgba.g, blue: rgba.b, alpha: alpha))
        ctx.setLineWidth(width)
        ctx.strokeEllipse(in: CGRect(x: c - radius, y: c - radius, width: radius * 2, height: radius * 2))
        guard let cg = ctx.makeImage() else { return img }
        // 클릭 좌표는 y 아래 비율, Core Image는 y 위
        let x = point.x * size.width, y = (1 - point.y) * size.height
        return CIImage(cgImage: cg)
            .transformed(by: CGAffineTransform(translationX: x - c, y: y - c))
            .composited(over: img)
            .cropped(to: img.extent)
    }

    /// 영상 내용의 한 영역을 모자이크(픽셀)나 흐림으로 가린다
    static func applyBlur(_ region: BlurRegion, to img: CIImage, size: CGSize) -> CIImage {
        let r = region.rect.standardized
        let rect = CGRect(x: r.minX * size.width, y: (1 - r.maxY) * size.height,
                          width: r.width * size.width, height: r.height * size.height).integral
            .intersection(CGRect(origin: .zero, size: size))
        guard rect.width > 1, rect.height > 1 else { return img }
        let short = min(size.width, size.height)
        let s = min(max(region.strength, 0), 1)
        let effected: CIImage
        switch region.style {
        case .pixelate:
            let block = max(4, short * (0.012 + 0.05 * s))
            effected = img.clampedToExtent().applyingFilter("CIPixellate", parameters: [
                kCIInputScaleKey: block,
                kCIInputCenterKey: CIVector(x: rect.minX, y: rect.minY),
            ])
        case .blur:
            effected = img.clampedToExtent().applyingGaussianBlur(sigma: short * (0.006 + 0.035 * s))
        }
        return effected.cropped(to: rect).composited(over: img)
    }

    /// 출력 시간 t에 영상 내용이 캔버스 어디에 어떻게 보이는지 (y는 위에서부터).
    /// - rect: 내용이 놓인 자리 (캔버스 좌표)
    /// - window: 그 자리에 보이는 내용 부분 (내용 비율 좌표, 확대하면 작아진다)
    /// 미리보기 위에서 모자이크 영역을 그릴 때 쓴다
    public static func contentGeometry(outputTime t: Double, canvas: CGSize, project: VideoProject,
                                       cursors: [UUID: CursorTrack]) -> (rect: CGRect, window: CGRect)? {
        guard let loc = project.locate(atOutput: t), let asset = project.asset(loc.clip.assetID), asset.kind != .audio,
              asset.width > 0, asset.height > 0 else { return nil }
        let canvasRect = CGRect(origin: .zero, size: canvas)
        let look = project.look
        let minSide = min(canvas.width, canvas.height)
        let inset = look.isPlain ? canvasRect : canvasRect.insetBy(dx: look.padding * minSide, dy: look.padding * minSide)
        let rect = aspectFit(asset.size, in: inset)
        let zooms = project.zooms.filter { $0.assetID == asset.id }
        let zoom = Zoom.state(atSource: loc.sourceTime, zooms: zooms, cursor: cursors[asset.id])
        let w = 1 / zoom.scale
        let window = CGRect(x: zoom.center.x - w / 2, y: zoom.center.y - w / 2, width: w, height: w)
        return (rect, window)
    }

    /// 확대한 이미지 (크기는 원본과 같다)
    static func applyZoom(_ img: CIImage, size: CGSize, zoom: ZoomState) -> CIImage {
        guard zoom.scale > 1.001 else { return img }
        let w = size.width / zoom.scale, h = size.height / zoom.scale
        let cx = zoom.center.x * size.width
        let cy = (1 - zoom.center.y) * size.height
        let crop = CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
        return img.clampedToExtent()
            .cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
            .transformed(by: CGAffineTransform(scaleX: zoom.scale, y: zoom.scale))
            .cropped(to: CGRect(origin: .zero, size: size))
    }

    /// 크기 비율을 지키며 rect 안 가운데에 맞춘 사각형
    public static func aspectFit(_ size: CGSize, in rect: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return rect }
        let s = min(rect.width / size.width, rect.height / size.height)
        let w = size.width * s, h = size.height * s
        return CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
    }

    private static func fade(_ img: CIImage, _ alpha: Double) -> CIImage {
        guard alpha < 0.999 else { return img }
        return img.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha)])
    }

    private static func roundedRect(_ rect: CGRect, radius: CGFloat, color: CIColor) -> CIImage {
        let f = CIFilter.roundedRectangleGenerator()
        f.extent = rect
        f.radius = Float(max(radius, 0))
        f.color = color
        return f.outputImage ?? CIImage(color: color).cropped(to: rect)
    }

    static func background(_ style: BackgroundStyle, canvas: CGRect) -> CIImage {
        switch style {
        case .none:
            return CIImage(color: CIColor.black).cropped(to: canvas)
        case .solid(let c):
            return CIImage(color: CIColor(red: c.r, green: c.g, blue: c.b)).cropped(to: canvas)
        case .gradient(let i):
            let (a, b) = Backgrounds.gradients[min(max(i, 0), Backgrounds.gradients.count - 1)]
            let f = CIFilter.linearGradient()
            f.point0 = CGPoint(x: canvas.minX, y: canvas.maxY) // 왼쪽 위
            f.point1 = CGPoint(x: canvas.maxX, y: canvas.minY) // 오른쪽 아래
            f.color0 = CIColor(red: a.r, green: a.g, blue: a.b)
            f.color1 = CIColor(red: b.r, green: b.g, blue: b.b)
            return (f.outputImage ?? CIImage(color: CIColor.black)).cropped(to: canvas)
        }
    }

    /// 텍스트 한 개를 캔버스 위 제자리에 그린 이미지 (가운데 정렬, 여러 줄 가능)
    public static func textImage(_ o: TextOverlay, canvas: CGSize) -> CIImage? {
        let text = o.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let fontSize = max(6, o.size * canvas.height)
        let font = Renderer.font(size: fontSize, name: o.fontName)
        var alignment = CTTextAlignment.center
        let paragraph = withUnsafeBytes(of: &alignment) { raw -> CTParagraphStyle in
            var setting = CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: raw.baseAddress!)
            return CTParagraphStyleCreate(&setting, 1)
        }
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): o.color.cgColor,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
        ]
        let generator = CIFilter.attributedTextImageGenerator()
        generator.scaleFactor = 1
        generator.text = NSAttributedString(string: text, attributes: attributes)
        guard var image = generator.outputImage, image.extent.width > 0 else { return nil }
        if o.outline {
            // 글자 모양을 검게 칠해 바깥으로 넓힌 것을 깔고 그 위에 글자를 얹는다
            // (CoreText 선 속성은 macOS 버전에 따라 이 생성기에서 그려지지 않는다)
            let black = CIFilter.colorMatrix()
            black.inputImage = image
            black.rVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            black.gVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            black.bVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            black.aVector = CIVector(x: 0, y: 0, z: 0, w: 0.9)
            let grow = CIFilter.morphologyMaximum()
            grow.inputImage = black.outputImage
            grow.radius = Float(max(1, fontSize * 0.07))
            if let edge = grow.outputImage {
                image = image.composited(over: edge)
            }
        }
        image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))

        if o.boxed {
            let pad = fontSize * 0.35
            let box = CGRect(x: -pad, y: -pad * 0.7, width: image.extent.width + pad * 2, height: image.extent.height + pad * 1.4)
            image = image.composited(over: roundedRect(box, radius: fontSize * 0.3, color: CIColor(red: 0, green: 0, blue: 0, alpha: CGFloat(min(max(o.boxOpacity ?? TextOverlay.defaultBoxOpacity, 0), 1)))))
            image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        }
        let cx = o.position.x * canvas.width
        let cy = (1 - o.position.y) * canvas.height
        return image.transformed(by: CGAffineTransform(translationX: cx - image.extent.width / 2, y: cy - image.extent.height / 2))
    }
}
