import CoreGraphics
import Foundation

/// 스크롤 캡처: 같은 영역을 스크롤하며 찍은 장면들을 겹치는 곳을 찾아 한 장으로 이어 붙인다.
///
/// 장면마다 앞 장면과 비교해
/// 1. 위·아래에서 그대로인 줄(고정된 머리글·바닥글)을 찾고,
/// 2. 그 사이(움직이는 띠)가 몇 줄 밀렸는지 찾아,
/// 3. 새로 드러난 줄만 덧붙인다. 머리글은 첫 장면에서, 바닥글은 마지막 장면에서 한 번만 쓴다.
/// 아래로 스크롤하는 것만 이어 붙이고, 위로 돌아가거나 너무 빨리 넘겨 겹치는 곳이 없으면 그 장면은 건너뛴다.
public struct ScrollStitcher {
    public enum Result: Equatable {
        /// 첫 장면
        case started
        /// rows줄이 새로 붙었다
        case appended(rows: Int)
        /// 움직이지 않았거나 위로 스크롤했다
        case unchanged
        /// 겹치는 곳을 못 찾았다 (너무 빨리 스크롤함)
        case lost
        /// 최대 높이에 닿았다
        case full
    }

    /// 줄 비교에 쓰는 가로 칸 수 (줄마다 이만큼으로 줄여 비교한다)
    static let columns = 64

    private struct Frame {
        let image: CGImage
        /// 줄마다 columns칸의 밝기
        let rows: [[UInt8]]
        var height: Int { rows.count }
    }

    private var last: Frame?
    private var pieces: [(image: CGImage, rows: Range<Int>)] = []
    private var footer = 0
    private var matched = false
    public let maxHeight: Int
    public private(set) var height = 0

    public init(maxHeight: Int = 30_000) {
        self.maxHeight = maxHeight
    }

    /// 지금까지 이어 붙인 높이 (픽셀)
    public var isEmpty: Bool { last == nil }

    public mutating func add(_ image: CGImage) -> Result {
        guard let frame = Self.frame(image) else { return .unchanged }
        guard let prev = last, prev.height == frame.height, prev.image.width == frame.image.width else {
            last = frame
            pieces = []
            matched = false
            footer = 0
            height = frame.height
            return .started
        }
        if height >= maxHeight { return .full }

        let h = frame.height
        // 1. 위·아래 그대로인 줄 (각각 높이의 1/3까지만 인정)
        var top = 0
        while top < h / 3, Self.diff(prev.rows[top], frame.rows[top]) < 1.5 { top += 1 }
        var bottom = 0
        while bottom < h / 3, Self.diff(prev.rows[h - 1 - bottom], frame.rows[h - 1 - bottom]) < 1.5 { bottom += 1 }
        let band = h - top - bottom
        if band < 16 { return .unchanged }
        if Self.bandDiff(prev, frame, from: top, to: h - bottom, shift: 0) < 1.5 { return .unchanged }

        // 2. 움직이는 띠가 몇 줄 밀렸는지
        guard let shift = Self.findShift(prev, frame, top: top, bottom: bottom) else {
            // 위로 스크롤했으면 거꾸로 맞는다: 경고 없이 건너뛴다
            return Self.findShift(frame, prev, top: top, bottom: bottom) != nil ? .unchanged : .lost
        }

        // 3. 새로 드러난 줄을 붙인다
        if !matched {
            matched = true
            footer = bottom
            pieces = [(prev.image, 0..<(h - footer))]
            height = h - footer
        }
        let end = h - footer
        let start = max(end - shift, top)
        let added = min(end - start, maxHeight - height)
        guard added > 0 else { return .full }
        pieces.append((frame.image, start..<(start + added)))
        height += added
        last = frame
        return .appended(rows: added)
    }

    /// 이어 붙인 한 장. 바닥글은 마지막 장면에서 붙인다
    public func compose() -> CGImage? {
        guard let last else { return nil }
        var parts = pieces
        if parts.isEmpty {
            parts = [(last.image, 0..<last.height)]
        } else if footer > 0 {
            parts.append((last.image, (last.height - footer)..<last.height))
        }
        let width = last.image.width
        let total = parts.reduce(0) { $0 + $1.rows.count }
        guard total > 0, let ctx = CGContext(data: nil, width: width, height: total, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: last.image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // CG는 아래가 원점이라 위에서부터 채우려면 y를 뒤집어 계산한다
        var y = total
        for part in parts {
            guard let slice = part.image.cropping(to: CGRect(x: 0, y: part.rows.lowerBound, width: width, height: part.rows.count)) else { continue }
            y -= part.rows.count
            ctx.draw(slice, in: CGRect(x: 0, y: y, width: width, height: part.rows.count))
        }
        return ctx.makeImage()
    }

    // MARK: - 비교

    private static func frame(_ image: CGImage) -> Frame? {
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        let cols = min(columns, w)
        var rows: [[UInt8]] = []
        rows.reserveCapacity(h)
        // 메모리의 첫 줄이 이미지 맨 위
        for y in 0..<h {
            var row = [UInt8](repeating: 0, count: cols)
            for c in 0..<cols {
                let x0 = c * w / cols, x1 = max(x0 + 1, (c + 1) * w / cols)
                var sum = 0
                for x in x0..<x1 {
                    let i = (y * w + x) * 4
                    sum += (Int(px[i]) * 3 + Int(px[i + 1]) * 6 + Int(px[i + 2])) / 10
                }
                row[c] = UInt8(sum / (x1 - x0))
            }
            rows.append(row)
        }
        return Frame(image: image, rows: rows)
    }

    /// 두 줄의 평균 밝기 차이
    static func diff(_ a: [UInt8], _ b: [UInt8]) -> Double {
        var s = 0
        for i in 0..<min(a.count, b.count) { s += abs(Int(a[i]) - Int(b[i])) }
        return Double(s) / Double(max(1, min(a.count, b.count)))
    }

    /// new의 y줄과 prev의 y+shift줄을 [from, to - shift)에서 비교한 평균 차이
    private static func bandDiff(_ prev: Frame, _ new: Frame, from: Int, to: Int, shift: Int, step: Int = 1) -> Double {
        var total = 0.0, n = 0
        var y = from
        while y + shift < to {
            total += diff(new.rows[y], prev.rows[y + shift])
            n += 1
            y += step
        }
        return n == 0 ? .infinity : total / Double(n)
    }

    /// 움직이는 띠가 위로 밀린 줄 수. 겹치는 부분이 띠의 1/8(최소 16줄) 이상이어야 믿는다
    private static func findShift(_ prev: Frame, _ new: Frame, top: Int, bottom: Int) -> Int? {
        let h = new.height
        let to = h - bottom
        let band = to - top
        let minOverlap = max(16, band / 8)
        guard band - minOverlap >= 1 else { return nil }
        // 줄마다 평균 밝기로 먼저 후보를 좁힌다
        let pm = prev.rows.map { Double($0.reduce(0) { $0 + Int($1) }) / Double($0.count) }
        let nm = new.rows.map { Double($0.reduce(0) { $0 + Int($1) }) / Double($0.count) }
        // 줄이 모두 비슷한 띠(빈 화면)는 어디로 밀렸는지 알 수 없다
        let mean = nm[top..<to].reduce(0, +) / Double(band)
        let spread = nm[top..<to].reduce(0) { $0 + abs($1 - mean) } / Double(band)
        guard spread > 0.5 else { return nil }

        var scored: [(shift: Int, score: Double)] = []
        for s in 1...(band - minOverlap) {
            var t = 0.0, n = 0
            var y = top
            while y + s < to {
                t += abs(nm[y] - pm[y + s])
                n += 1
                y += 2
            }
            scored.append((s, t / Double(max(n, 1))))
        }
        scored.sort { $0.score < $1.score }
        var best: (shift: Int, score: Double)?
        for c in scored.prefix(8) {
            let d = bandDiff(prev, new, from: top, to: to, shift: c.shift)
            if d < (best?.score ?? .infinity) { best = (c.shift, d) }
        }
        guard let best, best.score < 3 else { return nil }
        return best.shift
    }
}
