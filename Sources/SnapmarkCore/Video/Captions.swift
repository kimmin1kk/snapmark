import CoreGraphics
import Foundation

/// 음성 인식으로 받은 말 한 조각 (보통 단어 하나). 시간은 그 미디어의 원본 기준 초
public struct SpokenWord: Equatable, Sendable {
    /// 인식된 글자 그대로 (앞뒤 띄어쓰기 포함, 이어 붙이면 문장이 된다)
    public var text: String
    public var start: Double
    public var end: Double

    public init(text: String, start: Double, end: Double) {
        self.text = text; self.start = start; self.end = end
    }
}

/// 받아쓴 말을 자막 줄로 나누고, 편집한 타임라인 시간에 맞춰 텍스트로 만든다
public enum Captions {
    /// 한 줄 최대 글자 수, 한 줄 최대 길이(초), 이보다 길게 쉬면 줄을 끊는다(초)
    public static let maxChars = 42
    public static let maxDuration = 5.0
    public static let pause = 0.7

    /// 말 조각들을 자막 줄로 묶는다. 문장이 끝나거나, 오래 쉬거나, 너무 길어지면 끊는다
    public static func lines(from words: [SpokenWord], maxChars: Int = maxChars, maxDuration: Double = maxDuration,
                             pause: Double = pause) -> [SpokenWord] {
        var lines: [SpokenWord] = []
        var current: SpokenWord?
        var endsSentence = false
        for w in words.sorted(by: { $0.start < $1.start }) where !w.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if var line = current {
                let joined = (line.text + w.text).trimmingCharacters(in: .whitespacesAndNewlines)
                let tooLong = joined.count > maxChars || w.end - line.start > maxDuration
                if endsSentence || tooLong || w.start - line.end > pause {
                    lines.append(line)
                    current = w
                } else {
                    line.text += w.text
                    line.end = max(line.end, w.end)
                    current = line
                }
            } else {
                current = w
            }
            endsSentence = w.text.trimmingCharacters(in: .whitespaces).last.map { ".?!。？！".contains($0) } ?? false
        }
        if let current { lines.append(current) }
        return lines.map { SpokenWord(text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines), start: $0.start, end: $0.end) }
    }

    /// 자막 줄(미디어 원본 시간)을 그 미디어를 쓰는 클립마다 결과 영상 시간으로 옮겨 텍스트로 만든다.
    /// 잘려 나간 부분은 빠지고, 배속은 그만큼 짧아진다. 바로 이어지는 자막은 틈 없이 붙여 깜빡이지 않게 한다
    public static func overlays(for lines: [SpokenWord], asset: UUID, in project: VideoProject,
                                size: Double = 0.045, position: CGPoint = CGPoint(x: 0.5, y: 0.88)) -> [TextOverlay] {
        let starts = project.outputStarts
        var out: [TextOverlay] = []
        for (i, clip) in project.clips.enumerated() where clip.assetID == asset {
            for line in lines {
                let s = max(line.start, clip.start), e = min(line.end, clip.end)
                guard e - s >= 0.15 else { continue }
                out.append(TextOverlay(text: line.text, at: starts[i] + (s - clip.start) / clip.speed,
                                       duration: (e - s) / clip.speed, size: size, position: position,
                                       boxed: true, isAutoCaption: true))
            }
        }
        out.sort { $0.at < $1.at }
        // 짧은 틈(0.4초 미만)은 앞 자막을 늘려 메우고, 너무 짧게 스치는 자막은 0.8초까지 늘린다
        for k in out.indices {
            let next = k + 1 < out.count ? out[k + 1].at : .infinity
            var d = max(out[k].duration, 0.8)
            if next - (out[k].at + out[k].duration) < 0.4 { d = max(out[k].duration, next - out[k].at) }
            out[k].duration = min(d, next - out[k].at)
        }
        return out
    }
}
