import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins

/// 영상 한 프레임에 확대와 꾸미기(배경, 여백, 둥근 모서리, 그림자)를 입힌다.
/// 미리보기와 내보내기가 같은 함수를 써서, 본 그대로 저장된다.
/// Core Image 좌표는 y가 위로 커진다 (커서·확대 중심은 y가 아래로 커지므로 여기서 뒤집는다)
public enum FrameCompositor {
    public static func render(source: CIImage, renderSize: CGSize, sourceTime: Double,
                              project: VideoProject, cursor: CursorTrack?) -> CIImage {
        let src = source.transformed(by: CGAffineTransform(translationX: -source.extent.minX, y: -source.extent.minY))
        let size = src.extent.size
        let canvas = CGRect(origin: .zero, size: renderSize)

        // 1. 확대: 중심 둘레를 잘라 원래 크기로 키운다
        let zoom = Zoom.state(atSource: sourceTime, zooms: project.zooms, cursor: cursor)
        let zoomed = applyZoom(src, size: size, zoom: zoom)

        let look = project.look
        if look.isPlain {
            return fit(zoomed, size: size, into: canvas).cropped(to: canvas)
        }

        // 2. 영상 자리: 여백을 빼고 비율 맞춰 가운데
        let minSide = min(canvas.width, canvas.height)
        let inset = canvas.insetBy(dx: look.padding * minSide, dy: look.padding * minSide)
        let videoRect = aspectFit(size, in: inset)
        let video = zoomed
            .transformed(by: CGAffineTransform(scaleX: videoRect.width / size.width, y: videoRect.height / size.height))
            .transformed(by: CGAffineTransform(translationX: videoRect.minX, y: videoRect.minY))

        // 3. 둥근 모서리
        let radius = look.cornerRadius * minSide
        var shaped = video.cropped(to: videoRect)
        if radius > 0.5 {
            let mask = roundedRect(videoRect, radius: radius, color: CIColor.white)
            shaped = video.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: CIImage(color: CIColor.clear).cropped(to: canvas),
                kCIInputMaskImageKey: mask,
            ])
        }

        // 4. 배경과 그림자
        var result = background(look.background, canvas: canvas)
        if look.shadow > 0.01 {
            let offset = 0.012 * minSide
            let shadow = roundedRect(videoRect.offsetBy(dx: 0, dy: -offset), radius: radius,
                                     color: CIColor(red: 0, green: 0, blue: 0, alpha: 0.55 * look.shadow))
                .applyingGaussianBlur(sigma: 0.025 * minSide * look.shadow)
            result = shadow.composited(over: result)
        }
        return shaped.composited(over: result).cropped(to: canvas)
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

    private static func fit(_ img: CIImage, size: CGSize, into canvas: CGRect) -> CIImage {
        guard size != canvas.size else { return img }
        let r = aspectFit(size, in: canvas)
        return img
            .transformed(by: CGAffineTransform(scaleX: r.width / size.width, y: r.height / size.height))
            .transformed(by: CGAffineTransform(translationX: r.minX, y: r.minY))
            .composited(over: CIImage(color: CIColor.black).cropped(to: canvas))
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
}
