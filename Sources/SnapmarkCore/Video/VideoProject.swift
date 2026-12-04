import CoreGraphics
import Foundation

// 시간은 모두 초(Double).
// - 원본 시간(source): 녹화 파일 안의 시간
// - 출력 시간(output): 자르고 속도를 바꾼 뒤 결과 영상의 시간

/// 녹화 중 기록한 커서 위치 한 점. x, y는 녹화 영역 안의 비율(0...1), y는 위에서부터
public struct CursorSample: Codable, Equatable {
    public var t: Double
    public var x: Double
    public var y: Double
    public init(t: Double, x: Double, y: Double) { self.t = t; self.x = x; self.y = y }
}

/// 녹화 중 커서 위치와 클릭 기록
public struct CursorTrack: Codable, Equatable {
    public var samples: [CursorSample]
    public var clicks: [CursorSample]

    public init(samples: [CursorSample] = [], clicks: [CursorSample] = []) {
        self.samples = samples.sorted { $0.t < $1.t }
        self.clicks = clicks.sorted { $0.t < $1.t }
    }

    /// t 앞뒤 window초 안의 커서 위치 평균. 화면 이동이 덜컥거리지 않게 한다 (편집할 때라 뒤쪽 값도 쓴다)
    public func smoothedPosition(at t: Double, window: Double = 0.5) -> CGPoint? {
        guard !samples.isEmpty else { return nil }
        let lo = lowerBound(t - window / 2)
        var sx = 0.0, sy = 0.0, n = 0.0
        var i = lo
        while i < samples.count, samples[i].t <= t + window / 2 {
            sx += samples[i].x; sy += samples[i].y; n += 1
            i += 1
        }
        if n > 0 { return CGPoint(x: sx / n, y: sy / n) }
        // 창 안에 기록이 없으면 가장 가까운 기록
        let j = min(max(lo, 0), samples.count - 1)
        let k = max(j - 1, 0)
        let best = abs(samples[j].t - t) < abs(samples[k].t - t) ? samples[j] : samples[k]
        return CGPoint(x: best.x, y: best.y)
    }

    private func lowerBound(_ t: Double) -> Int {
        var lo = 0, hi = samples.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if samples[mid].t < t { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }
}

/// 타임라인의 클립 한 조각: 원본의 [start, end)를 speed배로 재생
public struct Clip: Codable, Equatable, Identifiable {
    public var id: UUID
    public var start: Double
    public var end: Double
    public var speed: Double

    public init(id: UUID = UUID(), start: Double, end: Double, speed: Double = 1) {
        self.id = id; self.start = start; self.end = end; self.speed = speed
    }

    public var sourceDuration: Double { end - start }
    public var outputDuration: Double { sourceDuration / speed }
}

/// 확대 구간. 시간은 원본 기준이라 클립을 잘라도 확대 위치가 어긋나지 않는다
public struct ZoomSegment: Codable, Equatable, Identifiable {
    public var id: UUID
    public var start: Double
    public var end: Double
    /// 1이면 확대 없음
    public var scale: Double
    /// 켜면 커서를 따라가고, 끄면 center에 고정
    public var followsCursor: Bool
    /// 고정 중심 (녹화 영역 안 비율, y는 위에서부터)
    public var center: CGPoint
    /// 클릭으로 자동 생성된 구간이면 true (자동 확대를 다시 만들 때 이것만 바뀐다)
    public var isAuto: Bool

    public init(id: UUID = UUID(), start: Double, end: Double, scale: Double = 2,
                followsCursor: Bool = true, center: CGPoint = CGPoint(x: 0.5, y: 0.5), isAuto: Bool = false) {
        self.id = id; self.start = start; self.end = end; self.scale = scale
        self.followsCursor = followsCursor; self.center = center; self.isAuto = isAuto
    }
}

public enum BackgroundStyle: Codable, Equatable {
    case none
    /// Backgrounds.gradients의 번호
    case gradient(Int)
    case solid(RGBA)
}

/// 꾸미기: 배경, 여백, 둥근 모서리, 그림자
public struct Look: Codable, Equatable {
    public var background: BackgroundStyle
    /// 화면 짧은 변 대비 여백 비율 (0...0.25)
    public var padding: Double
    /// 화면 짧은 변 대비 모서리 반지름 비율 (0...0.08)
    public var cornerRadius: Double
    /// 그림자 세기 (0...1)
    public var shadow: Double

    public init(background: BackgroundStyle = .none, padding: Double = 0, cornerRadius: Double = 0, shadow: Double = 0) {
        self.background = background; self.padding = padding; self.cornerRadius = cornerRadius; self.shadow = shadow
    }

    /// 배경을 켤 때 쓰는 보기 좋은 기본값
    public static let styled = Look(background: .gradient(0), padding: 0.08, cornerRadius: 0.025, shadow: 0.6)

    public var isPlain: Bool { background == .none && padding == 0 && cornerRadius == 0 }
}

public enum Backgrounds {
    /// 왼쪽 위 → 오른쪽 아래 그라데이션 프리셋
    public static let gradients: [(RGBA, RGBA)] = [
        (RGBA(r: 1.00, g: 0.47, b: 0.36), RGBA(r: 0.42, g: 0.27, b: 0.96)), // 코랄 → 보라 (아이콘 색)
        (RGBA(r: 0.36, g: 0.55, b: 1.00), RGBA(r: 0.62, g: 0.30, b: 0.98)), // 파랑 → 보라
        (RGBA(r: 0.10, g: 0.75, b: 0.65), RGBA(r: 0.15, g: 0.40, b: 0.90)), // 청록 → 파랑
        (RGBA(r: 1.00, g: 0.75, b: 0.30), RGBA(r: 1.00, g: 0.38, b: 0.45)), // 노랑 → 핑크
        (RGBA(r: 0.98, g: 0.92, b: 0.86), RGBA(r: 0.86, g: 0.88, b: 0.95)), // 크림 → 연회색
        (RGBA(r: 0.14, g: 0.15, b: 0.20), RGBA(r: 0.30, g: 0.30, b: 0.40)), // 먹색
        (RGBA(r: 0.05, g: 0.08, b: 0.20), RGBA(r: 0.25, g: 0.10, b: 0.40)), // 밤하늘
        (RGBA(r: 0.55, g: 0.85, b: 0.45), RGBA(r: 0.10, g: 0.55, b: 0.45)), // 연두 → 초록
    ]
}

/// 편집 상태 전체. 녹화 폴더의 project.json으로 저장된다
public struct VideoProject: Codable, Equatable {
    public var sourceDuration: Double
    /// 출력 순서대로. 원본 시간도 겹치지 않고 오름차순을 유지한다
    public var clips: [Clip]
    public var zooms: [ZoomSegment]
    public var look: Look
    public var volume: Double
    public var muted: Bool

    public init(sourceDuration: Double, clips: [Clip]? = nil, zooms: [ZoomSegment] = [], look: Look = Look(),
                volume: Double = 1, muted: Bool = false) {
        self.sourceDuration = sourceDuration
        self.clips = clips ?? [Clip(start: 0, end: sourceDuration)]
        self.zooms = zooms
        self.look = look
        self.volume = volume
        self.muted = muted
    }
}
