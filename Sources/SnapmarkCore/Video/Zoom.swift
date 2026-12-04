import CoreGraphics
import Foundation

/// 지금 프레임의 확대 상태
public struct ZoomState: Equatable {
    /// 1이면 확대 없음
    public var scale: Double
    /// 화면 중심 (녹화 영역 안 비율, y는 위에서부터). 확대해도 영역 밖이 보이지 않게 맞춘 값
    public var center: CGPoint

    public static let identity = ZoomState(scale: 1, center: CGPoint(x: 0.5, y: 0.5))
}

public enum Zoom {
    /// 확대 들어가고 나오는 시간 (초)
    public static let ramp = 0.45
    /// 클릭 사이 간격이 이보다 짧으면 한 확대 구간으로 묶는다
    public static let clusterGap = 2.0
    public static let leadIn = 0.5
    public static let holdAfter = 1.5

    /// 클릭 기록으로 자동 확대 구간을 만든다. 가까운 클릭은 묶고, 겹치는 구간은 합친다
    public static func autoSegments(from clicks: [CursorSample], duration: Double, scale: Double = 2,
                                    asset: UUID = VideoProject.recordingAssetID) -> [ZoomSegment] {
        let sorted = clicks.sorted { $0.t < $1.t }.filter { $0.t >= 0 && $0.t <= duration }
        var clusters: [[CursorSample]] = []
        for c in sorted {
            if let last = clusters.last?.last, c.t - last.t < clusterGap {
                clusters[clusters.count - 1].append(c)
            } else {
                clusters.append([c])
            }
        }
        var out: [ZoomSegment] = []
        for cluster in clusters {
            let first = cluster.first!, last = cluster.last!
            let start = max(0, first.t - leadIn)
            let end = min(duration, last.t + holdAfter)
            guard end - start > ramp else { continue }
            if let prev = out.last, start <= prev.end {
                out[out.count - 1].end = max(prev.end, end)
            } else {
                out.append(ZoomSegment(assetID: asset, start: start, end: end, scale: scale, followsCursor: true,
                                       center: CGPoint(x: first.x, y: first.y), isAuto: true))
            }
        }
        return out
    }

    /// 부드럽게 시작하고 끝나는 곡선 (0...1 → 0...1)
    public static func ease(_ p: Double) -> Double {
        let x = min(max(p, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// 원본 시간 t의 확대 상태
    public static func state(atSource t: Double, zooms: [ZoomSegment], cursor: CursorTrack?) -> ZoomState {
        guard let seg = zooms.first(where: { t >= $0.start && t <= $0.end }), seg.scale > 1.001 else { return .identity }
        let r = min(ramp, (seg.end - seg.start) / 2)
        let p = ease(min((t - seg.start) / r, (seg.end - t) / r, 1))
        let scale = 1 + (seg.scale - 1) * p
        var center = seg.center
        if seg.followsCursor, let pos = cursor?.smoothedPosition(at: t) { center = pos }
        // 들어가고 나올 때 가운데에서 목표 지점으로 함께 움직인다
        center = CGPoint(x: 0.5 + (center.x - 0.5) * p, y: 0.5 + (center.y - 0.5) * p)
        return ZoomState(scale: scale, center: clampCenter(center, scale: scale))
    }

    /// 확대한 화면이 녹화 영역 밖으로 나가지 않게 중심을 맞춘다
    public static func clampCenter(_ c: CGPoint, scale: Double) -> CGPoint {
        let half = 0.5 / max(scale, 1)
        return CGPoint(x: min(max(c.x, half), 1 - half), y: min(max(c.y, half), 1 - half))
    }
}
