import Foundation

/// 복사·붙여넣기 단위: 타임라인의 한 항목
public enum TimelineItem: Codable, Equatable {
    case clip(Clip), audio(AudioClip), text(TextOverlay), blur(BlurRegion), zoom(ZoomSegment)
}

/// 영상 트랙의 한 시점: 어느 클립의 원본 몇 초인지
public struct ClipLocation: Equatable {
    public var index: Int
    public var clip: Clip
    public var sourceTime: Double
    /// 이 클립이 출력에서 시작하는 시간
    public var outputStart: Double
}

/// 자르기·나누기·속도·순서 바꾸기 같은 타임라인 편집과 시간 변환
extension VideoProject {
    /// 클립이 이보다 짧아지지 않게 한다 (초)
    public static let minimumClip = 0.1
    /// 이미지를 넣을 때 기본 길이 (초)
    public static let defaultImageDuration = 3.0

    /// 결과 영상 길이: 영상 트랙, 텍스트, 오디오 중 가장 늦게 끝나는 것
    public var outputDuration: Double {
        let video = videoDuration
        let text = texts.map(\.end).max() ?? 0
        let audio = audioClips.map(\.outputEnd).max() ?? 0
        let blur = blurs.map(\.end).max() ?? 0
        return max(video, text, audio, blur)
    }

    /// 영상 트랙만의 길이 (전환으로 겹친 만큼 짧다)
    public var videoDuration: Double {
        guard let last = clips.last else { return 0 }
        return outputStarts[clips.count - 1] + last.outputDuration
    }

    /// i번째 클립이 앞 클립과 실제로 겹치는 시간. 두 클립 길이의 절반을 넘지 않는다
    public func effectiveTransition(at i: Int) -> Double {
        guard i > 0, clips.indices.contains(i) else { return 0 }
        let wanted = min(max(clips[i].transition, 0), Clip.maxTransition)
        return max(0, min(wanted, clips[i - 1].outputDuration / 2, clips[i].outputDuration / 2))
    }

    /// 각 클립의 출력 시작 시간 (전환이 있으면 앞 클립 끝보다 그만큼 일찍 시작한다)
    public var outputStarts: [Double] {
        var starts: [Double] = []
        starts.reserveCapacity(clips.count)
        for i in clips.indices {
            starts.append(i == 0 ? 0 : starts[i - 1] + clips[i - 1].outputDuration - effectiveTransition(at: i))
        }
        return starts
    }

    /// 출력 시간 t에 보이는 영상 클립과 그 원본 시간 (전환 중이면 들어오는 클립). 영상 트랙이 끝난 뒤면 nil
    public func locate(atOutput t: Double) -> ClipLocation? {
        let starts = outputStarts
        guard !clips.isEmpty else { return nil }
        // 0초 앞(음수)은 첫 클립의 처음으로 본다
        let i = starts.lastIndex(where: { $0 <= t + 1e-9 }) ?? 0
        let end = starts[i] + clips[i].outputDuration
        let isLast = i == clips.count - 1
        guard t < end || (isLast && t <= end + 1e-6) else { return nil }
        return location(i, at: t, starts: starts)
    }

    private func location(_ i: Int, at t: Double, starts: [Double]) -> ClipLocation {
        let c = clips[i]
        let local = min(max(t - starts[i], 0), c.outputDuration)
        return ClipLocation(index: i, clip: c, sourceTime: c.start + local * c.speed, outputStart: starts[i])
    }

    /// 출력 시간 t가 전환 중이면 나가는 앞 클립의 위치와 진행(0...1, 1이면 들어오는 클립만 보인다)
    public func transition(atOutput t: Double) -> (outgoing: ClipLocation, progress: Double)? {
        guard let loc = locate(atOutput: t), loc.index > 0 else { return nil }
        let d = effectiveTransition(at: loc.index)
        guard d > 0.001, t < loc.outputStart + d else { return nil }
        let starts = outputStarts
        return (location(loc.index - 1, at: t, starts: starts), min(max((t - loc.outputStart) / d, 0), 1))
    }

    public func clipIndex(atOutput t: Double) -> Int? { locate(atOutput: max(0, t))?.index }

    /// 출력 시간 → 원본 시간 (영상 트랙 기준)
    public func sourceTime(atOutput t: Double) -> Double { locate(atOutput: max(0, t))?.sourceTime ?? 0 }

    /// 어떤 미디어의 원본 시간 → 출력 시간. 그 부분이 잘려 나갔으면 nil (여러 번 쓰였으면 처음)
    public func outputTime(atSource s: Double, asset: UUID = VideoProject.recordingAssetID) -> Double? {
        let starts = outputStarts
        for (i, c) in clips.enumerated() where c.assetID == asset && s >= c.start && s <= c.end {
            return starts[i] + (s - c.start) / c.speed
        }
        return nil
    }

    /// 원본 시간 → 출력 시간. 잘려 나간 부분이면 바로 다음(없으면 끝) 남은 지점으로 붙인다
    public func outputTimeClamped(atSource s: Double, asset: UUID = VideoProject.recordingAssetID) -> Double {
        if let t = outputTime(atSource: s, asset: asset) { return t }
        let starts = outputStarts
        for (i, c) in clips.enumerated() where c.assetID == asset && c.start > s { return starts[i] }
        return videoDuration
    }

    // MARK: - 영상 트랙 편집

    /// 출력 시간 t에서 클립을 둘로 나눈다. 끝에 너무 가까우면 아무것도 안 하고 false
    @discardableResult
    public mutating func split(atOutput t: Double) -> Bool {
        guard let loc = locate(atOutput: t) else { return false }
        let c = loc.clip, s = loc.sourceTime
        guard s - c.start >= Self.minimumClip, c.end - s >= Self.minimumClip else { return false }
        clips[loc.index].end = s
        clips[loc.index].fadeOut = 0
        var second = c
        second.id = UUID()
        second.start = s
        second.fadeIn = 0
        second.transition = 0
        clips.insert(second, at: loc.index + 1)
        return true
    }

    /// 클립을 지운다
    @discardableResult
    public mutating func deleteClip(_ id: UUID) -> Bool {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return false }
        clips.remove(at: i)
        return true
    }

    /// 클립을 to 자리로 옮긴다 (to는 옮기기 전 배열 기준 삽입 위치)
    public mutating func moveClip(_ id: UUID, to index: Int) {
        guard let from = clips.firstIndex(where: { $0.id == id }) else { return }
        let clip = clips.remove(at: from)
        let target = min(max(from < index ? index - 1 : index, 0), clips.count)
        clips.insert(clip, at: target)
    }

    public mutating func setSpeed(_ speed: Double, for id: UUID) {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return }
        clips[i].speed = min(max(speed, 0.25), 8)
    }

    /// 미디어가 허락하는 원본 범위 (이미지는 길이 제한 없음)
    private func sourceLimit(for clip: Clip) -> Double {
        guard let a = asset(clip.assetID), a.kind != .image else { return .infinity }
        return a.duration
    }

    /// 클립 앞쪽을 원본 시간 s로 옮긴다 (0과 자기 끝 사이)
    public mutating func trimStart(of id: UUID, to s: Double) {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return }
        if asset(clips[i].assetID)?.kind == .image {
            // 이미지는 앞쪽을 줄이면 길이가 줄어든다
            let length = max(clips[i].end - (s - clips[i].start), Self.minimumClip)
            clips[i].start = 0
            clips[i].end = length
            return
        }
        clips[i].start = min(max(s, 0), clips[i].end - Self.minimumClip)
    }

    /// 클립 뒤쪽을 원본 시간 s로 옮긴다 (자기 시작과 미디어 끝 사이)
    public mutating func trimEnd(of id: UUID, to s: Double) {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return }
        clips[i].end = max(min(s, sourceLimit(for: clips[i])), clips[i].start + Self.minimumClip)
    }

    /// 출력 길이를 d초로 맞추도록 속도를 바꾼다 (자르지 않는다). 0.25×–8× 안에서
    public mutating func setOutputDuration(_ d: Double, for id: UUID) {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return }
        clips[i].speed = min(max(clips[i].sourceDuration / max(d, 0.05), 0.25), 8)
    }

    /// 타임라인에서 클립 뒤끝을 끈다. origin은 끌기 시작할 때의 클립, delta는 끈 거리(출력 초).
    /// - stretch(⌥)면 자르지 않고 속도로 길이를 맞춘다
    /// - 아니면 자르되, 원본 끝을 넘겨 늘린 만큼은 느리게 재생한다
    public mutating func resizeEnd(of origin: Clip, byOutput delta: Double, stretch: Bool) {
        guard let i = clips.firstIndex(where: { $0.id == origin.id }) else { return }
        clips[i] = origin
        if asset(origin.assetID)?.kind == .image {
            trimEnd(of: origin.id, to: origin.end + delta)
            return
        }
        if stretch {
            setOutputDuration(origin.outputDuration + delta, for: origin.id)
            return
        }
        let want = origin.end + delta * origin.speed
        let limit = sourceLimit(for: origin)
        if want <= limit {
            trimEnd(of: origin.id, to: want)
        } else {
            clips[i].end = limit
            setOutputDuration(origin.outputDuration + delta, for: origin.id)
        }
    }

    /// 타임라인에서 클립 앞끝을 끈다 (오른쪽으로 끌면 delta가 양수 = 짧아짐). 규칙은 resizeEnd와 같다
    public mutating func resizeStart(of origin: Clip, byOutput delta: Double, stretch: Bool) {
        guard let i = clips.firstIndex(where: { $0.id == origin.id }) else { return }
        clips[i] = origin
        if asset(origin.assetID)?.kind == .image {
            trimStart(of: origin.id, to: origin.start + delta)
            return
        }
        if stretch {
            setOutputDuration(origin.outputDuration - delta, for: origin.id)
            return
        }
        let want = origin.start + delta * origin.speed
        if want >= 0 {
            trimStart(of: origin.id, to: want)
        } else {
            clips[i].start = 0
            setOutputDuration(origin.outputDuration - delta, for: origin.id)
        }
    }

    /// 미디어를 영상 트랙의 index 자리에 넣는다 (nil이면 맨 끝). 넣은 클립 ID
    @discardableResult
    public mutating func insertClip(asset id: UUID, at index: Int? = nil) -> UUID? {
        guard let a = asset(id), a.kind != .audio else { return nil }
        let end = a.kind == .image ? Self.defaultImageDuration : a.duration
        let clip = Clip(assetID: id, start: 0, end: max(end, Self.minimumClip))
        clips.insert(clip, at: min(max(index ?? clips.count, 0), clips.count))
        return clip.id
    }

    /// 출력 시간 t가 클립 경계 중 어디에 가장 가까운지 (넣을 자리)
    public func insertionIndex(atOutput t: Double) -> Int {
        let starts = outputStarts
        for (i, c) in clips.enumerated() where t < starts[i] + c.outputDuration / 2 { return i }
        return clips.count
    }

    // MARK: - 오디오·텍스트

    /// 오디오(또는 영상의 소리)를 출력 시간 at에 넣는다
    @discardableResult
    public mutating func insertAudio(asset id: UUID, at t: Double) -> UUID? {
        guard let a = asset(id), a.kind != .image, a.duration > 0 else { return nil }
        let clip = AudioClip(assetID: id, start: 0, end: a.duration, at: max(0, t))
        audioClips.append(clip)
        return clip.id
    }

    public mutating func moveAudio(_ id: UUID, to t: Double) {
        guard let i = audioClips.firstIndex(where: { $0.id == id }) else { return }
        audioClips[i].at = max(0, t)
    }

    public mutating func trimAudioStart(_ id: UUID, to s: Double) {
        guard let i = audioClips.firstIndex(where: { $0.id == id }) else { return }
        let c = audioClips[i]
        let newStart = min(max(s, 0), c.end - Self.minimumClip)
        audioClips[i].at = max(0, c.at + (newStart - c.start))
        audioClips[i].start = newStart
        // 되풀이 중이면 끝은 그대로 두고, 볼륨 점도 같은 출력 시각에 남긴다
        let moved = audioClips[i].at - c.at
        if let loop = c.loopLength { audioClips[i].loopLength = max(loop - moved, Self.minimumClip) }
        audioClips[i].levels = c.levels.map { var l = $0; l.t -= moved; return l }
    }

    /// 끝을 원본 시각 s로 다듬는다. 되풀이 중이면 원본은 그대로 두고 되풀이 길이를 바꾼다
    public mutating func trimAudioEnd(_ id: UUID, to s: Double) {
        guard let i = audioClips.firstIndex(where: { $0.id == id }) else { return }
        if audioClips[i].loopLength != nil {
            audioClips[i].loopLength = max(s - audioClips[i].start, Self.minimumClip)
            return
        }
        let limit = asset(audioClips[i].assetID)?.duration ?? .infinity
        audioClips[i].end = max(min(s, limit), audioClips[i].start + Self.minimumClip)
    }

    /// 되풀이를 켜면 다른 영상 내용 끝까지 채우고(이미 그보다 길면 지금 길이), 끄면 한 번만 돈다
    public mutating func setAudioLoop(_ id: UUID, _ on: Bool) {
        guard let i = audioClips.firstIndex(where: { $0.id == id }) else { return }
        let c = audioClips[i]
        if on {
            var others = self; others.audioClips.remove(at: i)
            audioClips[i].loopLength = max(others.outputDuration - c.at, c.sourceLength)
        } else {
            audioClips[i].loopLength = nil
        }
    }

    /// 출력 시각 t부터 ramp초 동안 이 클립 볼륨 배율을 volume으로 바꾼다 (다음 변화까지 유지). 같은 자리의 변화는 바꿔 쓴다
    public mutating func setAudioLevel(_ id: UUID, atOutput t: Double, to volume: Double, ramp: Double = 1) {
        guard let i = audioClips.firstIndex(where: { $0.id == id }) else { return }
        let local = min(max(t - audioClips[i].at, 0), audioClips[i].duration)
        var levels = audioClips[i].levels.filter { abs($0.t - local) > 0.05 }
        levels.append(AudioLevel(t: local, volume: min(max(volume, 0), 1), ramp: max(ramp, 0)))
        audioClips[i].levels = levels.sorted { $0.t < $1.t }
    }

    // MARK: - 내레이션에 맞추기

    /// 내레이션에 맞출 영상 클립 범위: 소리가 시작할 때 보이는 클립부터, 다음 내레이션이 시작하는 클립 바로 앞까지
    /// (다음 내레이션이 없으면 영상 끝까지). 다음 내레이션은 이 소리보다 뒤에 시작하는 되풀이하지 않는 오디오 클립
    public func narrationScene(for audioID: UUID) -> ClosedRange<Int>? {
        guard let a = audioClips.first(where: { $0.id == audioID }), !clips.isEmpty else { return nil }
        let starts = outputStarts
        let first = starts.lastIndex(where: { $0 <= a.at + 0.0001 }) ?? 0
        var last = clips.count - 1
        if let next = audioClips.filter({ $0.id != audioID && $0.loopLength == nil && $0.at > a.at + 0.01 }).map(\.at).min(),
           let nextClip = starts.lastIndex(where: { $0 <= next + 0.0001 }) {
            last = nextClip - 1
        }
        return first...max(first, last)
    }

    public struct NarrationFit: Equatable {
        public var clips: ClosedRange<Int>
        public var oldLength: Double
        public var newLength: Double
        /// 0.25×–8× 끝에 걸려 다 맞추지 못했다
        public var limited: Bool
    }

    /// 내레이션(오디오 클립)이 덮는 장면의 영상 클립 속도를 같은 비율로 바꿔, 장면이 내레이션 끝 + tail초에 끝나게 한다.
    /// 영상은 자르지 않고(이미지는 길이를 바꾼다) 클립끼리의 빠르기 비율은 그대로 둔다.
    /// 장면 뒤의 텍스트·가리기·오디오는 늘어난 만큼 밀고, 장면 안의 것은 같은 비율로 늘이거나 줄인다. 내레이션 자신은 그대로 둔다
    @discardableResult
    public mutating func fitScene(toNarration audioID: UUID, tail: Double = 0.5) -> NarrationFit? {
        guard let a = audioClips.first(where: { $0.id == audioID }), a.loopLength == nil,
              let range = narrationScene(for: audioID) else { return nil }
        func sceneEnd() -> Double { outputStarts[range.upperBound] + clips[range.upperBound].outputDuration }
        let sceneStart = outputStarts[range.lowerBound]
        let oldEnd = sceneEnd()
        let target = a.outputEnd + max(tail, 0) - sceneStart
        guard target > Self.minimumClip, oldEnd - sceneStart > 0.001 else { return nil }

        // 전환 겹침 때문에 한 번에 딱 맞지 않을 수 있어 몇 번 되풀이한다
        for _ in 0..<8 {
            let current = sceneEnd() - sceneStart
            if abs(current - target) < 0.002 { break }
            let k = target / current
            var changed = false
            for i in range {
                if asset(clips[i].assetID)?.kind == .image {
                    let end = clips[i].start + max(clips[i].sourceDuration * k, Self.minimumClip)
                    changed = changed || abs(end - clips[i].end) > 1e-9
                    clips[i].end = end
                } else {
                    let speed = min(max(clips[i].speed / k, 0.25), 8)
                    changed = changed || abs(speed - clips[i].speed) > 1e-9
                    clips[i].speed = speed
                }
            }
            if !changed { break }
        }

        // 다른 항목의 시각을 옮긴다
        let newEnd = sceneEnd()
        let scale = (newEnd - sceneStart) / (oldEnd - sceneStart)
        func map(_ t: Double) -> Double {
            if t <= sceneStart { return t }
            if t < oldEnd { return sceneStart + (t - sceneStart) * scale }
            return t + (newEnd - oldEnd)
        }
        for i in texts.indices {
            let s = map(texts[i].at), e = map(texts[i].end)
            texts[i].at = s; texts[i].duration = max(e - s, Self.minimumClip)
        }
        for i in blurs.indices {
            let s = map(blurs[i].at), e = map(blurs[i].end)
            blurs[i].at = s; blurs[i].duration = max(e - s, Self.minimumClip)
        }
        for i in audioClips.indices where audioClips[i].id != audioID {
            let c = audioClips[i]
            let at = map(c.at)
            audioClips[i].at = at
            // 볼륨 변화는 장면에 붙어 있으므로 같이 옮기고, 되풀이 음악은 끝도 따라간다
            audioClips[i].levels = c.levels.map { var l = $0; l.t = map(c.at + l.t) - at; return l }
            if c.loopLength != nil { audioClips[i].loopLength = max(map(c.outputEnd) - at, Self.minimumClip) }
        }
        return NarrationFit(clips: range, oldLength: oldEnd - sceneStart, newLength: newEnd - sceneStart,
                            limited: abs(newEnd - sceneStart - target) > 0.05)
    }

    // MARK: - 확대 구간

    /// 확대 구간이 쓰는 미디어에서 확대가 갈 수 있는 끝 (이미지는 그 클립 길이)
    private func zoomLimit(for zoom: ZoomSegment, clip: Clip) -> Double {
        guard let a = asset(zoom.assetID), a.kind != .image else { return clip.end }
        return a.duration
    }

    /// 확대 구간을 출력 시간 t에서 시작하도록 옮긴다. 그 자리가 같은 미디어의 클립이어야 옮겨진다
    public mutating func moveZoom(_ id: UUID, toOutputStart t: Double) {
        guard let i = zooms.firstIndex(where: { $0.id == id }), let loc = locate(atOutput: max(0, t)),
              loc.clip.assetID == zooms[i].assetID else { return }
        let length = zooms[i].end - zooms[i].start
        let start = min(loc.sourceTime, max(0, zoomLimit(for: zooms[i], clip: loc.clip) - length))
        zooms[i].start = start
        zooms[i].end = start + length
        zooms[i].isAuto = false
    }

    /// 확대 구간의 앞끝(start=true)이나 뒤끝을 출력 시간 t로 옮긴다 (같은 미디어 위에서만, 최소 0.3초)
    public mutating func resizeZoom(_ id: UUID, start: Bool, toOutput t: Double) {
        guard let i = zooms.firstIndex(where: { $0.id == id }), let loc = locate(atOutput: max(0, t)),
              loc.clip.assetID == zooms[i].assetID else { return }
        if start {
            zooms[i].start = max(0, min(loc.sourceTime, zooms[i].end - 0.3))
        } else {
            zooms[i].end = min(max(loc.sourceTime, zooms[i].start + 0.3), zoomLimit(for: zooms[i], clip: loc.clip))
        }
        zooms[i].isAuto = false
    }

    /// 출력 시간 t에 적용되는 모자이크·흐림 영역
    public func blurs(atOutput t: Double) -> [BlurRegion] {
        blurs.filter { t >= $0.at && t < $0.end }
    }

    // MARK: - 복사·붙여넣기

    /// 이 항목이 출력에서 끝나는 시간 (복제할 때 바로 뒤에 놓으려고)
    public func outputEnd(of item: TimelineItem) -> Double {
        switch item {
        case .clip(let c):
            guard let i = clips.firstIndex(where: { $0.id == c.id }) else { return videoDuration }
            return outputStarts[i] + clips[i].outputDuration
        case .audio(let a): return a.outputEnd
        case .text(let t): return t.end
        case .blur(let b): return b.end
        case .zoom(let z): return outputTimeClamped(atSource: z.end, asset: z.assetID)
        }
    }

    /// 항목을 출력 시간 t에 새 ID로 붙여 넣는다. 붙여 넣은 항목을 돌려준다
    /// - 영상 클립은 t에 가까운 클립 경계에 끼운다
    /// - 확대는 t에 있는 클립 위로 옮긴다 (다른 미디어면 그 미디어로 바꾼다)
    @discardableResult
    public mutating func paste(_ item: TimelineItem, atOutput t: Double) -> TimelineItem? {
        let t = max(0, t)
        switch item {
        case .clip(var c):
            guard asset(c.assetID) != nil else { return nil }
            c.id = UUID()
            clips.insert(c, at: insertionIndex(atOutput: t))
            return .clip(c)
        case .audio(var a):
            guard asset(a.assetID) != nil else { return nil }
            a.id = UUID(); a.at = t
            audioClips.append(a)
            return .audio(a)
        case .text(var x):
            x.id = UUID(); x.at = t
            texts.append(x)
            return .text(x)
        case .blur(var b):
            b.id = UUID(); b.at = t
            blurs.append(b)
            return .blur(b)
        case .zoom(var z):
            guard let loc = locate(atOutput: t) else { return nil }
            let length = z.end - z.start
            z.id = UUID()
            z.assetID = loc.clip.assetID
            let limit = asset(loc.clip.assetID).map { $0.kind == .image ? loc.clip.end : $0.duration } ?? loc.clip.end
            z.start = min(loc.sourceTime, max(0, limit - length))
            z.end = min(z.start + length, limit)
            z.isAuto = false
            zooms.append(z)
            zooms.sort { $0.start < $1.start }
            return .zoom(z)
        }
    }

    /// 항목을 지운다
    public mutating func remove(_ item: TimelineItem) {
        switch item {
        case .clip(let c): clips.removeAll { $0.id == c.id }
        case .audio(let a): audioClips.removeAll { $0.id == a.id }
        case .text(let x): texts.removeAll { $0.id == x.id }
        case .blur(let b): blurs.removeAll { $0.id == b.id }
        case .zoom(let z): zooms.removeAll { $0.id == z.id }
        }
    }

    /// 출력 시간 t에 보이는 텍스트들 (나중에 넣은 것이 위)
    public func texts(atOutput t: Double) -> [TextOverlay] {
        texts.filter { t >= $0.at && t < $0.end }
    }

    /// 미디어를 지우고, 그 미디어를 쓰던 클립·오디오·확대도 함께 지운다
    public mutating func removeAsset(_ id: UUID) {
        assets.removeAll { $0.id == id }
        clips.removeAll { $0.assetID == id }
        audioClips.removeAll { $0.assetID == id }
        zooms.removeAll { $0.assetID == id }
    }

    /// 이 미디어를 쓰는 곳이 몇 군데인지
    public func usageCount(of id: UUID) -> Int {
        clips.filter { $0.assetID == id }.count + audioClips.filter { $0.assetID == id }.count
    }
}
