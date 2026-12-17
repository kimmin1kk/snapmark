import CoreGraphics
import Foundation

// 시간은 모두 초(Double).
// - 원본 시간(source): 각 미디어 파일 안의 시간
// - 출력 시간(output): 자르고 붙이고 속도를 바꾼 뒤 결과 영상의 시간

/// 녹화 중 기록한 커서 위치 한 점. x, y는 녹화 영역 안의 비율(0...1), y는 위에서부터
public struct CursorSample: Codable, Equatable {
    public var t: Double
    public var x: Double
    public var y: Double
    /// 클릭일 때만: 누른 앱과 화면 요소 (단계 가이드 설명에 쓴다)
    public var target: ClickTarget?
    public init(t: Double, x: Double, y: Double, target: ClickTarget? = nil) {
        self.t = t; self.x = x; self.y = y; self.target = target
    }
}

/// 클릭한 곳이 무엇이었는지. 손쉬운 사용 권한이 없으면 앱 이름만 남는다
public struct ClickTarget: Codable, Equatable {
    /// 앱 이름 (예: TextEdit)
    public var app: String?
    /// 요소 종류, 시스템 언어로 (예: 버튼, button)
    public var role: String?
    /// 요소 이름 (예: 저장)
    public var title: String?
    /// 오른쪽 클릭
    public var secondary: Bool?
    public init(app: String? = nil, role: String? = nil, title: String? = nil, secondary: Bool? = nil) {
        self.app = app; self.role = role; self.title = title; self.secondary = secondary
    }
}

/// 녹화 중 커서 위치와 클릭 기록
public struct CursorTrack: Codable, Equatable {
    public var samples: [CursorSample]
    public var clicks: [CursorSample]
    /// 녹화 화면의 픽셀/포인트 배율 (Retina는 2). 다시 그리는 커서 크기를 실제 크기에 맞출 때 쓴다
    public var scale: Double?

    public init(samples: [CursorSample] = [], clicks: [CursorSample] = [], scale: Double? = nil) {
        self.samples = samples.sorted { $0.t < $1.t }
        self.clicks = clicks.sorted { $0.t < $1.t }
        self.scale = scale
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
        let j = min(max(lo, 0), samples.count - 1)
        let k = max(j - 1, 0)
        let best = abs(samples[j].t - t) < abs(samples[k].t - t) ? samples[j] : samples[k]
        return CGPoint(x: best.x, y: best.y)
    }

    /// 다시 그리는 커서 위치. smoothing(0...1)만큼 앞뒤를 평균해 흔들림을 줄이되,
    /// 클릭 순간에는 실제 위치로 붙여서 누른 곳이 어긋나지 않게 한다
    public func cursorPosition(at t: Double, smoothing: Double) -> CGPoint? {
        guard !samples.isEmpty else { return nil }
        let raw = smoothedPosition(at: t, window: 0)
        let window = 0.02 + 0.3 * min(max(smoothing, 0), 1)
        guard let smooth = smoothedPosition(at: t, window: window), let raw else { return raw }
        // 가장 가까운 클릭과의 시간 차: 0.15초 안이면 실제 위치 쪽으로 섞는다
        let nearest = clicks.map { abs($0.t - t) }.min() ?? .infinity
        let k = nearest < 0.15 ? 1 - nearest / 0.15 : 0
        return CGPoint(x: smooth.x + (raw.x - smooth.x) * k, y: smooth.y + (raw.y - smooth.y) * k)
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

// MARK: - 미디어

/// 라이브러리에 들어 있는 파일 하나 (녹화, 가져온 영상·이미지·오디오)
public struct MediaAsset: Codable, Equatable, Identifiable {
    public enum Kind: String, Codable { case video, image, audio }

    public var id: UUID
    public var kind: Kind
    /// 프로젝트 폴더 기준 상대 경로이거나 절대 경로
    public var path: String
    public var name: String
    /// 영상·오디오 길이 (이미지는 0)
    public var duration: Double
    /// 영상·이미지 크기 (픽셀)
    public var width: Double
    public var height: Double
    public var hasAudio: Bool
    /// Snapmark로 녹화한 파일 (커서 기록이 있어 자동 확대를 쓸 수 있다)
    public var isRecording: Bool
    /// 커서를 영상에 굽지 않고 기록만 해서, 편집기가 다시 그리는 녹화 (예전 녹화는 nil: 커서가 영상에 들어 있다)
    public var cursorOverlay: Bool?
    /// 녹화와 함께 따로 녹음한 마이크 파일 (프로젝트 폴더 기준 상대 경로이거나 절대 경로). 영상 클립과 같이 잘리고 빨라진다
    public var micPath: String?
    /// 녹화와 함께 따로 찍은 카메라 파일 (micPath와 같은 규칙). 편집기가 화면 위에 작은 창으로 얹는다
    public var cameraPath: String?
    /// 카메라 파일이 녹화보다 늦게 시작한 시간 (초). 녹화 시각 t의 카메라 프레임은 카메라 파일의 t - cameraOffset
    public var cameraOffset: Double?

    public init(id: UUID = UUID(), kind: Kind, path: String, name: String, duration: Double = 0,
                width: Double = 0, height: Double = 0, hasAudio: Bool = false, isRecording: Bool = false,
                micPath: String? = nil) {
        self.id = id; self.kind = kind; self.path = path; self.name = name; self.duration = duration
        self.width = width; self.height = height; self.hasAudio = hasAudio; self.isRecording = isRecording
        self.micPath = micPath
    }

    public func micURL(relativeTo folder: URL) -> URL? {
        micPath.map { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : folder.appendingPathComponent($0) }
    }

    public func cameraURL(relativeTo folder: URL) -> URL? {
        cameraPath.map { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : folder.appendingPathComponent($0) }
    }

    public var size: CGSize { CGSize(width: width, height: height) }

    public func url(relativeTo folder: URL) -> URL {
        path.hasPrefix("/") ? URL(fileURLWithPath: path) : folder.appendingPathComponent(path)
    }
}

// MARK: - 타임라인 요소

/// 영상 트랙의 클립 한 조각: 미디어의 [start, end)를 speed배로 재생 (이미지는 start=0, end=보여 줄 길이)
public struct Clip: Codable, Equatable, Identifiable {
    public var id: UUID
    public var assetID: UUID
    public var start: Double
    public var end: Double
    public var speed: Double
    public var volume: Double
    /// 따로 녹음한 마이크 볼륨 (녹화 클립에만 쓰인다). volume은 영상 파일에 든 소리(시스템 소리)
    public var micVolume: Double
    /// 클립 앞뒤에서 배경으로 스며들고 나오는 시간 (초)
    public var fadeIn: Double
    public var fadeOut: Double
    /// 앞 클립에서 이 클립으로 넘어갈 때 겹쳐 섞는 시간 (초, 0이면 바로 이어짐). 앞 클립 끝과 겹치는 만큼 영상이 짧아진다
    public var transition: Double

    public init(id: UUID = UUID(), assetID: UUID = VideoProject.recordingAssetID, start: Double, end: Double,
                speed: Double = 1, volume: Double = 1, micVolume: Double = 1, fadeIn: Double = 0, fadeOut: Double = 0,
                transition: Double = 0) {
        self.id = id; self.assetID = assetID; self.start = start; self.end = end
        self.speed = speed; self.volume = volume; self.micVolume = micVolume; self.fadeIn = fadeIn; self.fadeOut = fadeOut
        self.transition = transition
    }

    /// 전환 시간의 최대값 (초)
    public static let maxTransition = 2.0

    public var sourceDuration: Double { end - start }
    public var outputDuration: Double { sourceDuration / speed }

    // 예전(v0.3) project.json에는 assetID, volume, 페이드가 없다
    private enum CodingKeys: String, CodingKey { case id, assetID, start, end, speed, volume, micVolume, fadeIn, fadeOut, transition }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        assetID = try c.decodeIfPresent(UUID.self, forKey: .assetID) ?? VideoProject.recordingAssetID
        start = try c.decode(Double.self, forKey: .start)
        end = try c.decode(Double.self, forKey: .end)
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? 1
        micVolume = try c.decodeIfPresent(Double.self, forKey: .micVolume) ?? 1
        fadeIn = try c.decodeIfPresent(Double.self, forKey: .fadeIn) ?? 0
        fadeOut = try c.decodeIfPresent(Double.self, forKey: .fadeOut) ?? 0
        transition = try c.decodeIfPresent(Double.self, forKey: .transition) ?? 0
    }
}

/// 오디오 트랙의 클립: 오디오(또는 영상의 소리)의 [start, end)를 출력 시간 at부터 재생.
/// loopLength가 있으면 그 구간을 그 길이만큼 되풀이한다 (배경음악 루프)
public struct AudioClip: Codable, Equatable, Identifiable {
    public var id: UUID
    public var assetID: UUID
    public var start: Double
    public var end: Double
    public var at: Double
    public var volume: Double
    public var fadeIn: Double
    public var fadeOut: Double
    /// 되풀이해서 채울 출력 길이 (없으면 한 번만)
    public var loopLength: Double?
    /// 볼륨 변화(시각순): t초부터 ramp초 동안 배율을 volume(0...1, volume에 곱한다)으로 옮기고 다음 변화까지 둔다.
    /// 장면마다 음악 층을 켜고 끈다
    public var levels: [AudioLevel]

    public init(id: UUID = UUID(), assetID: UUID, start: Double, end: Double, at: Double,
                volume: Double = 0.6, fadeIn: Double = 0.5, fadeOut: Double = 1,
                loopLength: Double? = nil, levels: [AudioLevel] = []) {
        self.id = id; self.assetID = assetID; self.start = start; self.end = end; self.at = at
        self.volume = volume; self.fadeIn = fadeIn; self.fadeOut = fadeOut
        self.loopLength = loopLength; self.levels = levels
    }

    private enum CodingKeys: String, CodingKey { case id, assetID, start, end, at, volume, fadeIn, fadeOut, loopLength, levels }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        assetID = try c.decode(UUID.self, forKey: .assetID)
        start = try c.decode(Double.self, forKey: .start)
        end = try c.decode(Double.self, forKey: .end)
        at = try c.decode(Double.self, forKey: .at)
        volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? 0.6
        fadeIn = try c.decodeIfPresent(Double.self, forKey: .fadeIn) ?? 0.5
        fadeOut = try c.decodeIfPresent(Double.self, forKey: .fadeOut) ?? 1
        loopLength = try c.decodeIfPresent(Double.self, forKey: .loopLength)
        levels = (try c.decodeIfPresent([AudioLevel].self, forKey: .levels) ?? []).sorted { $0.t < $1.t }
    }

    /// 원본에서 한 번 도는 길이
    public var sourceLength: Double { end - start }
    /// 출력에서 차지하는 길이 (되풀이하면 그 길이)
    public var duration: Double { loopLength.map { max($0, 0) } ?? sourceLength }
    public var outputEnd: Double { at + duration }

    /// 출력에 놓을 원본 조각들: (원본 시작, 길이, 클립 안 시각)
    public var pieces: [(sourceStart: Double, length: Double, offset: Double)] {
        let once = sourceLength
        guard once > 0.001 else { return [] }
        var out: [(Double, Double, Double)] = []
        var offset = 0.0
        while offset < duration - 0.0005 {
            let length = min(once, duration - offset)
            out.append((start, length, offset))
            offset += length
        }
        return out
    }

    /// 볼륨 변화만 본 배율 (클립 안 시각 t). 변화 전에는 1
    public func level(at t: Double) -> Double {
        var v = 1.0
        for (i, c) in levels.enumerated() {
            if t < c.t { break }
            let next = i + 1 < levels.count ? levels[i + 1].t : .infinity
            let rampEnd = min(c.t + max(c.ramp, 0), next)
            let reached = c.ramp > 0.0001 ? min(1, (min(t, rampEnd) - c.t) / c.ramp) : 1
            v += (c.volume - v) * reached
            if t < rampEnd { return v }
        }
        return v
    }

    /// 페이드까지 넣은 배율 (클립 안 시각 t, volume은 곱하지 않음)
    public func gain(at t: Double) -> Double {
        let length = duration
        let inLen = min(fadeIn, length / 2), outLen = min(fadeOut, length / 2)
        var g = level(at: t)
        if inLen > 0.01, t < inLen { g *= max(0, t / inLen) }
        if outLen > 0.01, t > length - outLen { g *= max(0, (length - t) / outLen) }
        return g
    }

    /// 볼륨이 꺾이는 점들 (클립 안 시각, 배율). 점 사이를 곧게 이으면 gain과 같다 (페이드와 볼륨 변화가 겹치는 곳은 근사).
    /// 바로 바뀌는 곳은 같은 시각에 앞 값과 뒤 값 두 점
    public var gainPoints: [(t: Double, gain: Double)] {
        let length = duration
        guard length > 0 else { return [] }
        let inLen = min(fadeIn, length / 2), outLen = min(fadeOut, length / 2)
        var times: Set<Double> = [0, length]
        if inLen > 0.01 { times.insert(inLen) }
        if outLen > 0.01 { times.insert(length - outLen) }
        for (i, l) in levels.enumerated() {
            let next = i + 1 < levels.count ? levels[i + 1].t : .infinity
            for x in [l.t, min(l.t + max(l.ramp, 0), next)] where x > 0 && x < length { times.insert(x) }
        }
        // 바로 바뀌는 곳은 같은 시각에 점 두 개 (앞 값, 뒤 값)
        var points: [(t: Double, gain: Double)] = []
        for x in times.sorted() {
            let after = gain(at: x)
            if x > 0, abs(gain(at: x - 0.0001) - after) > 0.001 { points.append((x, gain(at: x - 0.0001))) }
            points.append((x, after))
        }
        return points
    }
}

/// 오디오 클립의 볼륨 변화: 클립 시작부터 t초에 ramp초 동안 배율을 volume(0...1)으로
public struct AudioLevel: Codable, Equatable {
    public var t: Double
    public var volume: Double
    public var ramp: Double
    public init(t: Double, volume: Double, ramp: Double = 1) { self.t = t; self.volume = volume; self.ramp = ramp }

    private enum CodingKeys: String, CodingKey { case t, volume, ramp }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        t = try c.decode(Double.self, forKey: .t)
        volume = try c.decode(Double.self, forKey: .volume)
        ramp = try c.decodeIfPresent(Double.self, forKey: .ramp) ?? 1
    }
}

/// 텍스트(제목·자막). 크기는 화면 높이 대비 비율, 위치는 화면 안 비율(가운데 기준, y는 위에서부터)
public struct TextOverlay: Codable, Equatable, Identifiable {
    public var id: UUID
    public var text: String
    public var at: Double
    public var duration: Double
    public var fontName: String?
    public var size: Double
    public var color: RGBA
    public var position: CGPoint
    /// 글자 뒤에 반투명 상자를 깐다 (자막처럼 잘 읽히게)
    public var boxed: Bool
    /// 음성에서 자동으로 만든 자막 (다시 만들 때 이것만 바꾼다)
    public var isAutoCaption: Bool
    /// 글자 둘레에 검은 테두리 (상자 없이도 밝은 화면에서 읽히게)
    public var outline: Bool
    /// 상자의 불투명도 (없으면 defaultBoxOpacity). 밝은 화면 위의 큰 강조 문구는 더 진하게
    public var boxOpacity: Double?
    public static let defaultBoxOpacity = 0.55

    public init(id: UUID = UUID(), text: String, at: Double, duration: Double = 3, fontName: String? = nil,
                size: Double = 0.06, color: RGBA = .white, position: CGPoint = CGPoint(x: 0.5, y: 0.85), boxed: Bool = true,
                isAutoCaption: Bool = false, outline: Bool = false) {
        self.id = id; self.text = text; self.at = at; self.duration = duration; self.fontName = fontName
        self.size = size; self.color = color; self.position = position; self.boxed = boxed
        self.isAutoCaption = isAutoCaption; self.outline = outline
    }

    private enum CodingKeys: String, CodingKey { case id, text, at, duration, fontName, size, color, position, boxed, isAutoCaption, outline, boxOpacity }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let base = TextOverlay(text: "", at: 0)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text = try c.decode(String.self, forKey: .text)
        at = try c.decode(Double.self, forKey: .at)
        duration = try c.decodeIfPresent(Double.self, forKey: .duration) ?? base.duration
        fontName = try c.decodeIfPresent(String.self, forKey: .fontName)
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? base.size
        color = try c.decodeIfPresent(RGBA.self, forKey: .color) ?? base.color
        position = try c.decodeIfPresent(CGPoint.self, forKey: .position) ?? base.position
        boxed = try c.decodeIfPresent(Bool.self, forKey: .boxed) ?? base.boxed
        isAutoCaption = try c.decodeIfPresent(Bool.self, forKey: .isAutoCaption) ?? false
        outline = try c.decodeIfPresent(Bool.self, forKey: .outline) ?? false
        boxOpacity = try c.decodeIfPresent(Double.self, forKey: .boxOpacity)
    }

    public var end: Double { at + duration }
}

/// 영상 일부를 가리는 모자이크·흐림 영역. 영역은 영상 내용 기준 비율(0...1, y는 위에서부터)이라
/// 확대·커서 따라가기로 화면이 움직여도 가린 내용을 따라간다
public struct BlurRegion: Codable, Equatable, Identifiable {
    public enum Style: String, Codable, CaseIterable { case pixelate, blur }

    public var id: UUID
    public var at: Double
    public var duration: Double
    public var rect: CGRect
    public var style: Style
    /// 0...1, 클수록 세게 가린다
    public var strength: Double

    public init(id: UUID = UUID(), at: Double, duration: Double = 3,
                rect: CGRect = CGRect(x: 0.35, y: 0.35, width: 0.3, height: 0.3), style: Style = .pixelate, strength: Double = 0.5) {
        self.id = id; self.at = at; self.duration = duration; self.rect = rect; self.style = style; self.strength = strength
    }

    /// project.json을 손이나 스크립트로 쓸 때 at과 rect만 있어도 된다 (나머지는 위 기본값, 방식은 모자이크)
    private enum CodingKeys: String, CodingKey { case id, at, duration, rect, style, strength }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let base = BlurRegion(at: 0)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        at = try c.decode(Double.self, forKey: .at)
        duration = try c.decodeIfPresent(Double.self, forKey: .duration) ?? base.duration
        rect = try c.decodeIfPresent(CGRect.self, forKey: .rect) ?? base.rect
        style = try c.decodeIfPresent(Style.self, forKey: .style) ?? base.style
        strength = try c.decodeIfPresent(Double.self, forKey: .strength) ?? base.strength
    }

    public var end: Double { at + duration }
}

/// 확대 구간. 시간은 그 미디어의 원본 기준이라 클립을 잘라도 확대 위치가 어긋나지 않는다
public struct ZoomSegment: Codable, Equatable, Identifiable {
    public var id: UUID
    public var assetID: UUID
    public var start: Double
    public var end: Double
    /// 1이면 확대 없음
    public var scale: Double
    /// 켜면 커서를 따라가고, 끄면 center에 고정
    public var followsCursor: Bool
    /// 고정 중심 (화면 안 비율, y는 위에서부터)
    public var center: CGPoint
    /// 클릭으로 자동 생성된 구간이면 true (자동 확대를 다시 만들 때 이것만 바뀐다)
    public var isAuto: Bool

    public init(id: UUID = UUID(), assetID: UUID = VideoProject.recordingAssetID, start: Double, end: Double, scale: Double = 2,
                followsCursor: Bool = true, center: CGPoint = CGPoint(x: 0.5, y: 0.5), isAuto: Bool = false) {
        self.id = id; self.assetID = assetID; self.start = start; self.end = end; self.scale = scale
        self.followsCursor = followsCursor; self.center = center; self.isAuto = isAuto
    }

    private enum CodingKeys: String, CodingKey { case id, assetID, start, end, scale, followsCursor, center, isAuto }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        assetID = try c.decodeIfPresent(UUID.self, forKey: .assetID) ?? VideoProject.recordingAssetID
        start = try c.decode(Double.self, forKey: .start)
        end = try c.decode(Double.self, forKey: .end)
        scale = try c.decode(Double.self, forKey: .scale)
        followsCursor = try c.decode(Bool.self, forKey: .followsCursor)
        center = try c.decode(CGPoint.self, forKey: .center)
        isAuto = try c.decode(Bool.self, forKey: .isAuto)
    }
}

// MARK: - 꾸미기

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

/// 결과 영상의 화면 비율
public enum AspectRatio: String, Codable, CaseIterable, Identifiable {
    case original, landscape16x9, portrait9x16, square, classic4x3
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .original: return "원본"
        case .landscape16x9: return "16:9 가로"
        case .portrait9x16: return "9:16 세로 (쇼츠·릴스)"
        case .square: return "1:1 정사각"
        case .classic4x3: return "4:3"
        }
    }

    /// 가로 ÷ 세로. 원본이면 nil
    public var ratio: Double? {
        switch self {
        case .original: return nil
        case .landscape16x9: return 16.0 / 9
        case .portrait9x16: return 9.0 / 16
        case .square: return 1
        case .classic4x3: return 4.0 / 3
        }
    }

    /// 기준 미디어 크기로 캔버스 크기를 정한다: 긴 변을 유지하고 비율을 맞춘다 (짝수로 맞춤)
    public func canvasSize(for source: CGSize) -> CGSize {
        let w = max(source.width, 2), h = max(source.height, 2)
        guard let r = ratio else { return CGSize(width: even(w), height: even(h)) }
        let long = max(w, h)
        return r >= 1 ? CGSize(width: even(long), height: even(long / r)) : CGSize(width: even(long * r), height: even(long))
    }

    /// 내보내기 해상도: 짧은 변을 shortSide로 맞춘다. 비율이 정해져 있으면 긴 변을 비율로 다시 계산해
    /// 반올림이 쌓이지 않게 한다 (16:9 1080p가 정확히 1920×1080)
    public func exportSize(canvas: CGSize, shortSide: CGFloat) -> CGSize {
        let short = even(shortSide)
        let long: CGFloat
        if let r = ratio {
            long = even(short * CGFloat(max(r, 1 / r)))
        } else {
            long = even(short * max(canvas.width, canvas.height) / max(min(canvas.width, canvas.height), 1))
        }
        return canvas.width >= canvas.height ? CGSize(width: long, height: short) : CGSize(width: short, height: long)
    }

    private func even(_ v: CGFloat) -> CGFloat { CGFloat(max(2, Int(v.rounded()) & ~1)) }
}

// MARK: - 프로젝트

/// 다시 그리는 커서 모양 (커서를 따로 기록한 녹화에만 쓰인다)
public struct CursorStyle: Codable, Equatable {
    public var visible: Bool
    /// 실제 커서 크기 대비 배율 (0.5...4)
    public var size: Double
    /// 움직임을 부드럽게 하는 정도 (0...1)
    public var smoothing: Double

    public static let sizeRange = 0.5...4.0

    public init(visible: Bool = true, size: Double = 1.5, smoothing: Double = 0.5) {
        self.visible = visible; self.size = size; self.smoothing = smoothing
    }

    private enum CodingKeys: String, CodingKey { case visible, size, smoothing }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let base = CursorStyle()
        visible = try c.decodeIfPresent(Bool.self, forKey: .visible) ?? base.visible
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? base.size
        smoothing = try c.decodeIfPresent(Double.self, forKey: .smoothing) ?? base.smoothing
    }
}

/// 녹화와 함께 찍은 카메라를 화면 위에 얹는 작은 창 (카메라 파일이 있는 녹화에만 보인다)
public struct CameraOverlay: Codable, Equatable {
    public enum Shape: String, Codable, CaseIterable { case circle, rounded }

    public var visible: Bool
    /// 창 가운데 위치 (캔버스 안 비율, y는 위에서부터)
    public var position: CGPoint
    /// 창 크기, 캔버스 짧은 변 대비 (0.1...0.5). 둥근 사각형은 가로 4:3
    public var size: Double
    public var shape: Shape
    /// 거울처럼 좌우를 뒤집는다 (카메라 앱처럼 보이게)
    public var mirrored: Bool

    public static let sizeRange = 0.1...0.5

    public init(visible: Bool = true, position: CGPoint = CGPoint(x: 0.86, y: 0.8), size: Double = 0.26,
                shape: Shape = .circle, mirrored: Bool = true) {
        self.visible = visible; self.position = position; self.size = size; self.shape = shape; self.mirrored = mirrored
    }

    /// 네 귀퉁이 자리 (여백을 두고). 창 크기와 캔버스 비율에 맞춘다
    public static func corner(right: Bool, bottom: Bool, size: Double, shape: Shape, canvas: CGSize) -> CGPoint {
        let short = min(canvas.width, canvas.height)
        let h = size * short, w = shape == .rounded ? h * 4 / 3 : h
        let margin = 0.04 * short
        let x = right ? canvas.width - margin - w / 2 : margin + w / 2
        let y = bottom ? canvas.height - margin - h / 2 : margin + h / 2
        return CGPoint(x: x / canvas.width, y: y / canvas.height)
    }

    private enum CodingKeys: String, CodingKey { case visible, position, size, shape, mirrored }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let base = CameraOverlay()
        visible = try c.decodeIfPresent(Bool.self, forKey: .visible) ?? base.visible
        position = try c.decodeIfPresent(CGPoint.self, forKey: .position) ?? base.position
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? base.size
        shape = try c.decodeIfPresent(Shape.self, forKey: .shape) ?? base.shape
        mirrored = try c.decodeIfPresent(Bool.self, forKey: .mirrored) ?? base.mirrored
    }
}

/// 녹화 중 클릭한 곳에 퍼지는 파동 표시
public struct ClickEffect: Codable, Equatable {
    public var enabled: Bool
    public var color: RGBA
    /// 파동이 가장 클 때 반지름, 영상 짧은 변 대비 (0.01...0.1)
    public var size: Double

    public static let duration = 0.5
    public static let sizeRange = 0.01...0.1

    public init(enabled: Bool = false, color: RGBA = RGBA(r: 1.0, g: 0.47, b: 0.36), size: Double = 0.035) {
        self.enabled = enabled; self.color = color; self.size = size
    }

    /// 새 녹화의 기본값 (켜짐)
    public static let on = ClickEffect(enabled: true)

    private enum CodingKeys: String, CodingKey { case enabled, color, size }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let base = ClickEffect()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? base.enabled
        color = try c.decodeIfPresent(RGBA.self, forKey: .color) ?? base.color
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? base.size
    }

    /// 소스 시간 t에 보이는 파동들: (클릭 위치, 진행 0...1)
    public func ripples(atSource t: Double, clicks: [CursorSample]) -> [(point: CGPoint, progress: Double)] {
        guard enabled else { return [] }
        return clicks.compactMap { c in
            let p = (t - c.t) / Self.duration
            return (0..<1).contains(p) ? (CGPoint(x: c.x, y: c.y), p) : nil
        }
    }
}

/// 편집 상태 전체. 녹화 폴더의 project.json으로 저장된다
public struct VideoProject: Codable, Equatable {
    /// 녹화 파일(recording.mov)의 고정 ID. 예전 project.json을 열 때도 이 ID로 이어 준다
    public static let recordingAssetID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    public var assets: [MediaAsset]
    /// 영상 트랙, 출력 순서대로
    public var clips: [Clip]
    public var audioClips: [AudioClip]
    public var texts: [TextOverlay]
    public var blurs: [BlurRegion]
    public var zooms: [ZoomSegment]
    public var look: Look
    public var aspect: AspectRatio
    public var volume: Double
    public var muted: Bool
    /// 클릭 표시 (녹화 클릭 기록이 있는 영상에만 보인다)
    public var clickEffect: ClickEffect
    /// 다시 그리는 커서 (커서를 따로 기록한 녹화에만 보인다)
    public var cursor: CursorStyle
    /// 자동 자막 모양 (자막을 만들거나 다시 만들 때, 스타일을 바꿀 때 모든 자동 자막에 쓴다)
    public var captionStyle: CaptionStyle
    /// 카메라 창 (카메라를 같이 찍은 녹화에만 보인다)
    public var camera: CameraOverlay

    public init(assets: [MediaAsset] = [], clips: [Clip] = [], audioClips: [AudioClip] = [], texts: [TextOverlay] = [],
                blurs: [BlurRegion] = [], zooms: [ZoomSegment] = [], look: Look = Look(), aspect: AspectRatio = .original,
                volume: Double = 1, muted: Bool = false, clickEffect: ClickEffect = ClickEffect(), cursor: CursorStyle = CursorStyle(),
                captionStyle: CaptionStyle = .classic, camera: CameraOverlay = CameraOverlay()) {
        self.assets = assets; self.clips = clips; self.audioClips = audioClips; self.texts = texts; self.blurs = blurs
        self.zooms = zooms; self.look = look; self.aspect = aspect; self.volume = volume; self.muted = muted
        self.clickEffect = clickEffect
        self.cursor = cursor
        self.captionStyle = captionStyle
        self.camera = camera
    }

    /// 녹화 하나로 시작하는 새 프로젝트
    public static func recording(duration: Double, width: Double, height: Double, hasAudio: Bool, name: String = "Recording") -> VideoProject {
        let asset = MediaAsset(id: recordingAssetID, kind: .video, path: "recording.mov", name: name,
                               duration: duration, width: width, height: height, hasAudio: hasAudio, isRecording: true)
        return VideoProject(assets: [asset], clips: [Clip(assetID: asset.id, start: 0, end: duration)], clickEffect: .on)
    }

    public func asset(_ id: UUID) -> MediaAsset? { assets.first { $0.id == id } }

    /// 캔버스 크기를 정할 기준 미디어: 녹화가 있으면 녹화, 없으면 첫 영상·이미지
    public var primaryAsset: MediaAsset? {
        assets.first { $0.isRecording } ?? clips.lazy.compactMap { asset($0.assetID) }.first { $0.kind != .audio }
    }

    /// 카메라를 같이 찍은 녹화가 있는지 (편집기가 카메라 설정을 보여 줄지)
    public var hasCamera: Bool { assets.contains { $0.cameraPath != nil } }

    public var canvasSize: CGSize {
        aspect.canvasSize(for: primaryAsset?.size ?? CGSize(width: 1920, height: 1080))
    }

    private enum CodingKeys: String, CodingKey { case assets, clips, audioClips, texts, blurs, zooms, look, aspect, volume, muted, clickEffect, cursor, captionStyle, camera, sourceDuration }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        assets = try c.decodeIfPresent([MediaAsset].self, forKey: .assets) ?? []
        clips = try c.decodeIfPresent([Clip].self, forKey: .clips) ?? []
        audioClips = try c.decodeIfPresent([AudioClip].self, forKey: .audioClips) ?? []
        texts = try c.decodeIfPresent([TextOverlay].self, forKey: .texts) ?? []
        blurs = try c.decodeIfPresent([BlurRegion].self, forKey: .blurs) ?? []
        zooms = try c.decodeIfPresent([ZoomSegment].self, forKey: .zooms) ?? []
        look = try c.decodeIfPresent(Look.self, forKey: .look) ?? Look()
        aspect = try c.decodeIfPresent(AspectRatio.self, forKey: .aspect) ?? .original
        volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? 1
        muted = try c.decodeIfPresent(Bool.self, forKey: .muted) ?? false
        clickEffect = try c.decodeIfPresent(ClickEffect.self, forKey: .clickEffect) ?? ClickEffect()
        cursor = try c.decodeIfPresent(CursorStyle.self, forKey: .cursor) ?? CursorStyle()
        captionStyle = try c.decodeIfPresent(CaptionStyle.self, forKey: .captionStyle) ?? .classic
        camera = try c.decodeIfPresent(CameraOverlay.self, forKey: .camera) ?? CameraOverlay()
        // 예전(v0.3) 형식: 녹화 하나 + sourceDuration. 녹화 자산을 만들어 이어 준다 (크기는 앱이 파일을 읽어 채운다)
        if assets.isEmpty, let duration = try c.decodeIfPresent(Double.self, forKey: .sourceDuration) {
            assets = [MediaAsset(id: Self.recordingAssetID, kind: .video, path: "recording.mov", name: "녹화",
                                 duration: duration, hasAudio: true, isRecording: true)]
        }
    }

    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(assets, forKey: .assets)
        try c.encode(clips, forKey: .clips)
        try c.encode(audioClips, forKey: .audioClips)
        try c.encode(texts, forKey: .texts)
        try c.encode(blurs, forKey: .blurs)
        try c.encode(zooms, forKey: .zooms)
        try c.encode(look, forKey: .look)
        try c.encode(aspect, forKey: .aspect)
        try c.encode(volume, forKey: .volume)
        try c.encode(muted, forKey: .muted)
        try c.encode(clickEffect, forKey: .clickEffect)
        try c.encode(cursor, forKey: .cursor)
        try c.encode(captionStyle, forKey: .captionStyle)
        try c.encode(camera, forKey: .camera)
    }
}
