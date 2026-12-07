import AppKit
import SnapmarkCore

/// 다시 그리는 커서에 macOS 시스템 화살표(NSCursor.arrow)를 쓰게 한다. 크게 키워도 깨지지 않게 4배로 한 번 그려 둔다
enum SystemCursor {
    static func install() {
        let cursor = NSCursor.arrow
        let image = cursor.image
        let pts = image.size
        guard pts.width > 0, pts.height > 0 else { return }
        let scale: CGFloat = 4
        var rect = CGRect(x: 0, y: 0, width: pts.width * scale, height: pts.height * scale)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return }
        // 진한 픽셀의 세로 범위 = 화살표 높이 (옅은 그림자는 뺀다)
        let w = cg.width, h = cg.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var top = h, bottom = -1
        for row in 0..<h {
            for col in 0..<w where data[(row * w + col) * 4 + 3] > 200 {
                top = min(top, row); bottom = max(bottom, row); break
            }
        }
        guard bottom > top else { return }
        let hot = cursor.hotSpot   // 그림 왼쪽 위 기준 (포인트)
        FrameCompositor.cursorSprite = .init(image: cg,
                                             hotSpot: CGPoint(x: hot.x / pts.width, y: hot.y / pts.height),
                                             heightPerArrow: Double(h) / Double(bottom - top + 1))
    }
}
