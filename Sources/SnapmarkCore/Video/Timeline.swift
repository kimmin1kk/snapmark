import Foundation

/// 자르기·나누기·속도 같은 타임라인 편집과 원본 ↔ 출력 시간 변환
extension VideoProject {
    /// 클립이 이보다 짧아지지 않게 한다 (초)
    public static let minimumClip = 0.1

    public var outputDuration: Double { clips.reduce(0) { $0 + $1.outputDuration } }

    /// 각 클립의 출력 시작 시간
    public var outputStarts: [Double] {
        var acc = 0.0
        return clips.map { c in defer { acc += c.outputDuration }; return acc }
    }

    /// 출력 시간 t가 들어 있는 클립 번호 (끝 시간은 마지막 클립)
    public func clipIndex(atOutput t: Double) -> Int? {
        guard !clips.isEmpty else { return nil }
        var acc = 0.0
        for (i, c) in clips.enumerated() {
            if t < acc + c.outputDuration { return i }
            acc += c.outputDuration
        }
        return clips.count - 1
    }

    /// 출력 시간 → 원본 시간
    public func sourceTime(atOutput t: Double) -> Double {
        guard let i = clipIndex(atOutput: max(0, t)) else { return 0 }
        let c = clips[i]
        let local = min(max(t - outputStarts[i], 0), c.outputDuration)
        return c.start + local * c.speed
    }

    /// 원본 시간 → 출력 시간. 잘려 나간 부분이면 nil
    public func outputTime(atSource s: Double) -> Double? {
        let starts = outputStarts
        for (i, c) in clips.enumerated() where s >= c.start && s <= c.end {
            return starts[i] + (s - c.start) / c.speed
        }
        return nil
    }

    /// 원본 시간 → 출력 시간. 잘려 나간 부분이면 바로 다음(없으면 이전) 남은 지점으로 붙인다
    public func outputTimeClamped(atSource s: Double) -> Double {
        if let t = outputTime(atSource: s) { return t }
        let starts = outputStarts
        for (i, c) in clips.enumerated() where c.start > s { return starts[i] }
        return outputDuration
    }

    // MARK: - 편집

    /// 출력 시간 t에서 클립을 둘로 나눈다. 끝에 너무 가까우면 아무것도 안 하고 false
    @discardableResult
    public mutating func split(atOutput t: Double) -> Bool {
        guard let i = clipIndex(atOutput: t) else { return false }
        let s = sourceTime(atOutput: t)
        let c = clips[i]
        guard s - c.start >= Self.minimumClip, c.end - s >= Self.minimumClip else { return false }
        clips[i].end = s
        clips.insert(Clip(start: s, end: c.end, speed: c.speed), at: i + 1)
        return true
    }

    /// 클립을 지운다. 마지막 남은 클립은 지우지 않는다
    @discardableResult
    public mutating func deleteClip(_ id: UUID) -> Bool {
        guard clips.count > 1, let i = clips.firstIndex(where: { $0.id == id }) else { return false }
        clips.remove(at: i)
        return true
    }

    public mutating func setSpeed(_ speed: Double, for id: UUID) {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return }
        clips[i].speed = min(max(speed, 0.25), 8)
    }

    /// 클립 앞쪽을 원본 시간 s로 옮긴다 (앞 클립 끝과 자기 끝 사이로 제한)
    public mutating func trimStart(of id: UUID, to s: Double) {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return }
        let lower = i > 0 ? clips[i - 1].end : 0
        clips[i].start = min(max(s, lower), clips[i].end - Self.minimumClip)
    }

    /// 클립 뒤쪽을 원본 시간 s로 옮긴다 (자기 시작과 다음 클립 시작 사이로 제한)
    public mutating func trimEnd(of id: UUID, to s: Double) {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return }
        let upper = i < clips.count - 1 ? clips[i + 1].start : sourceDuration
        clips[i].end = max(min(s, upper), clips[i].start + Self.minimumClip)
    }
}
