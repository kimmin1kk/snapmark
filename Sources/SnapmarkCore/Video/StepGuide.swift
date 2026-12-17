import CoreGraphics
import Foundation

/// 단계 가이드 한 단계: 편집한 영상에서 클릭 한 번
public struct GuideStep: Equatable {
    public var number: Int
    /// 결과 영상의 시간
    public var outputTime: Double
    /// 클릭한 곳 (그 미디어 안 비율, y는 위에서부터)
    public var point: CGPoint
    public var assetID: UUID
    public var target: ClickTarget?
}

/// 단계 가이드: 녹화 중 클릭마다 그 순간의 화면과 설명을 남긴다 (Windows 단계 레코더처럼).
/// 편집을 따르므로 잘라 낸 구간의 클릭은 빠지고, 순서는 편집한 영상 순서다
public enum StepGuide {
    /// 이 시간 안에 거의 같은 곳을 다시 누른 것은 두 번 클릭으로 보고 한 단계로 친다
    public static let doubleClickGap = 0.5
    public static let doubleClickDistance = 0.02

    public static func steps(project: VideoProject, cursors: [UUID: CursorTrack]) -> [GuideStep] {
        let starts = project.outputStarts
        var found: [GuideStep] = []
        for (i, clip) in project.clips.enumerated() {
            guard let track = cursors[clip.assetID] else { continue }
            for c in track.clicks where c.t >= clip.start && c.t <= clip.end {
                // 녹화 영역 밖을 누른 것은 화면에 표시할 수 없어서 뺀다
                guard (0...1).contains(c.x), (0...1).contains(c.y) else { continue }
                found.append(GuideStep(number: 0, outputTime: starts[i] + (c.t - clip.start) / clip.speed,
                                       point: CGPoint(x: c.x, y: c.y), assetID: clip.assetID, target: c.target))
            }
        }
        found.sort { $0.outputTime < $1.outputTime }
        var out: [GuideStep] = []
        for s in found {
            if let last = out.last, last.assetID == s.assetID, s.outputTime - last.outputTime < doubleClickGap,
               hypot(s.point.x - last.point.x, s.point.y - last.point.y) < doubleClickDistance { continue }
            var s = s
            s.number = out.count + 1
            out.append(s)
        }
        return out
    }

    /// 미디어 안 비율 점 → 캔버스 좌표 (y는 위에서부터). 확대 중이면 확대한 화면에서의 자리
    /// - rect, window: FrameCompositor.contentGeometry 결과
    public static func canvasPoint(_ p: CGPoint, rect: CGRect, window: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + (p.x - window.minX) / window.width * rect.width,
                y: rect.minY + (p.y - window.minY) / window.height * rect.height)
    }

    /// 단계 설명 한 줄. 사람이 나중에 고쳐 쓰는 초안이다
    public static func describe(_ target: ClickTarget?, korean: Bool) -> String {
        let right = target?.secondary == true
        let app = target?.app.flatMap { $0.isEmpty ? nil : $0 }
        let title = target?.title.flatMap { t -> String? in
            let s = t.trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : String(s.prefix(60))
        }
        let role = target?.role.flatMap { $0.isEmpty ? nil : $0 }
        if korean {
            let verb = right ? "오른쪽 클릭" : "클릭"
            let what = title.map { t in role.map { "“\(t)” \($0)" } ?? "“\(t)”" }
            switch (app, what) {
            case let (a?, w?): return "\(a)에서 \(w) \(verb)"
            case let (nil, w?): return "\(w) \(verb)"
            case let (a?, nil): return "\(a)에서 표시한 곳 \(verb)"
            case (nil, nil): return "표시한 곳 \(verb)"
            }
        } else {
            let verb = right ? "Right-click" : "Click"
            let what = title.map { t in role.map { "the “\(t)” \($0.lowercased())" } ?? "“\(t)”" }
            switch (app, what) {
            case let (a?, w?): return "In \(a), \(verb.lowercased()) \(w)"
            case let (nil, w?): return "\(verb) \(w)"
            case let (a?, nil): return "In \(a), \(verb.lowercased()) the marked spot"
            case (nil, nil): return "\(verb) the marked spot"
            }
        }
    }

    /// 가이드 Markdown. 이미지는 같은 폴더 기준 상대 경로
    public static func markdown(title: String, steps: [(text: String, image: String)], korean: Bool) -> String {
        var s = "# \(title)\n\n"
        s += korean ? "Snapmark로 만든 단계 가이드입니다. 단계 \(steps.count)개.\n" : "A step guide made with Snapmark. \(steps.count) steps.\n"
        for (i, step) in steps.enumerated() {
            s += "\n## \(i + 1). \(step.text)\n\n![\(korean ? "단계" : "Step") \(i + 1)](\(step.image))\n"
        }
        return s
    }
}
