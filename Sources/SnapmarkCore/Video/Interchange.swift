import Foundation

/// 다른 편집 툴로 넘기는 타임라인 문서. 클립마다 이미 자르고 배속까지 입힌 파일을 받아
/// 차례대로 놓기만 하므로, 툴마다 다른 배속·자르기 문법에 기대지 않는다.
///
/// - FCPXML 1.10: Final Cut Pro, DaVinci Resolve
/// - Final Cut Pro 7 XML (xmeml 5): Premiere Pro, DaVinci Resolve
/// - SRT: 텍스트와 자막
public enum Interchange {
    /// 한 줄에 놓이는 파일 하나
    public struct Item: Equatable {
        public var name: String
        public var url: URL
        /// 타임라인에서 시작하는 시각 (초)
        public var offset: Double
        /// 길이 (초)
        public var duration: Double
        public var hasVideo: Bool
        public var hasAudio: Bool

        public init(name: String, url: URL, offset: Double, duration: Double, hasVideo: Bool, hasAudio: Bool) {
            self.name = name; self.url = url; self.offset = offset; self.duration = duration
            self.hasVideo = hasVideo; self.hasAudio = hasAudio
        }
    }

    public struct Caption: Equatable {
        public var text: String
        public var at: Double
        public var duration: Double
        public init(text: String, at: Double, duration: Double) { self.text = text; self.at = at; self.duration = duration }
    }

    /// 모든 시각을 이 프레임 단위로 맞춘다 (툴들이 프레임 경계가 아닌 시각을 싫어한다)
    public static let fps = 30

    public static func frames(_ seconds: Double) -> Int { max(0, Int((seconds * Double(fps)).rounded())) }

    /// FCPXML 시간 표기: 프레임 수/fps
    static func rational(_ seconds: Double) -> String {
        let f = frames(seconds)
        return f == 0 ? "0s" : "\(f * 100)/\(fps * 100)s"
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    // MARK: - FCPXML

    public static func fcpxml(title: String, width: Int, height: Int, video: [Item], audio: [Item]) -> String {
        let all = video + audio
        let total = (video.map { $0.offset + $0.duration } + audio.map { $0.offset + $0.duration }).max() ?? 0
        var res = [#"    <format id="r0" name="FFVideoFormatRateUndefined" frameDuration="100/\#(fps * 100)s" width="\#(width)" height="\#(height)"/>"#]
        for (i, it) in all.enumerated() {
            var a = #"    <asset id="a\#(i + 1)" name="\#(escape(it.name))" start="0s" duration="\#(rational(it.duration))""#
            a += it.hasVideo ? #" hasVideo="1" format="r0""# : ""
            a += it.hasAudio ? #" hasAudio="1" audioSources="1" audioChannels="2" audioRate="48000""# : ""
            a += ">\n      <media-rep kind=\"original-media\" src=\"\(escape(it.url.absoluteString))\"/>\n    </asset>"
            res.append(a)
        }
        // 영상은 주 줄(spine)에 차례대로, 빈 곳은 gap으로. 오디오는 그 시각의 영상 클립에 연결한다
        var spine: [String] = []
        var cursor = 0
        for (i, it) in video.enumerated() {
            let start = frames(it.offset)
            if start > cursor {
                spine.append(#"        <gap name="Gap" offset="\#(rational(Double(cursor) / Double(fps)))" duration="\#(rational(Double(start - cursor) / Double(fps)))"/>"#)
                cursor = start
            }
            let len = frames(it.duration)
            var clip = #"        <asset-clip ref="a\#(i + 1)" name="\#(escape(it.name))" offset="\#(rational(Double(cursor) / Double(fps)))" duration="\#(rational(Double(len) / Double(fps)))" format="r0" tcFormat="NDF""#
            // 이 클립 구간에서 시작하는 오디오를 연결한다 (시각은 클립 안 시각)
            let attached = audio.enumerated().filter { _, a in
                let f = frames(a.offset); return f >= cursor && (f < cursor + len || i == video.count - 1)
            }
            if attached.isEmpty {
                clip += "/>"
            } else {
                clip += ">"
                for (j, a) in attached {
                    let local = Double(frames(a.offset) - cursor) / Double(fps)
                    clip += "\n          " + #"<asset-clip ref="a\#(video.count + j + 1)" name="\#(escape(a.name))" lane="-\#(j + 1)" offset="\#(rational(local))" duration="\#(rational(a.duration))"/>"#
                }
                clip += "\n        </asset-clip>"
            }
            spine.append(clip)
            cursor += len
        }
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE fcpxml>
        <fcpxml version="1.10">
          <resources>
        \(res.joined(separator: "\n"))
          </resources>
          <library>
            <event name="Snapmark">
              <project name="\(escape(title))">
                <sequence format="r0" duration="\(rational(total))" tcStart="0s" tcFormat="NDF" audioLayout="stereo" audioRate="48k">
                  <spine>
        \(spine.joined(separator: "\n"))
                  </spine>
                </sequence>
              </project>
            </event>
          </library>
        </fcpxml>

        """
    }

    // MARK: - Final Cut Pro 7 XML (xmeml)

    public static func xmeml(title: String, width: Int, height: Int, video: [Item], audio: [Item]) -> String {
        let rate = "<rate><timebase>\(fps)</timebase><ntsc>FALSE</ntsc></rate>"
        let total = frames((video.map { $0.offset + $0.duration } + audio.map { $0.offset + $0.duration }).max() ?? 0)
        func file(_ id: String, _ it: Item) -> String {
            var media = ""
            if it.hasVideo {
                media += "<video><samplecharacteristics>\(rate)<width>\(width)</width><height>\(height)</height></samplecharacteristics></video>"
            }
            if it.hasAudio {
                media += "<audio><samplecharacteristics><depth>16</depth><samplerate>48000</samplerate></samplecharacteristics><channelcount>2</channelcount></audio>"
            }
            return "<file id=\"\(id)\"><name>\(escape(it.name))</name><pathurl>\(escape(it.url.absoluteString))</pathurl>\(rate)<duration>\(frames(it.duration))</duration><media>\(media)</media></file>"
        }
        func clip(_ id: String, _ fileID: String, _ it: Item, track: String) -> String {
            let s = frames(it.offset), d = frames(it.duration)
            return "<clipitem id=\"\(id)\"><name>\(escape(it.name))</name><duration>\(d)</duration>\(rate)<start>\(s)</start><end>\(s + d)</end><in>0</in><out>\(d)</out>\(file(fileID, it))<sourcetrack><mediatype>\(track)</mediatype><trackindex>1</trackindex></sourcetrack></clipitem>"
        }
        let v = video.enumerated().map { i, it in clip("v\(i + 1)", "f\(i + 1)", it, track: "video") }.joined(separator: "\n")
        // 영상 파일의 소리는 첫 오디오 트랙, 따로 넣은 오디오는 하나씩 다음 트랙에
        let videoAudio = video.enumerated().filter { $0.element.hasAudio }.map { i, it in
            clip("va\(i + 1)", "f\(i + 1)", it, track: "audio")
        }.joined(separator: "\n")
        let extra = audio.enumerated().map { j, it in
            "<track>\(clip("a\(j + 1)", "fa\(j + 1)", it, track: "audio"))</track>"
        }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE xmeml>
        <xmeml version="5">
          <sequence id="sequence-1">
            <name>\(escape(title))</name>
            <duration>\(total)</duration>
            \(rate)
            <media>
              <video>
                <format><samplecharacteristics>\(rate)<width>\(width)</width><height>\(height)</height></samplecharacteristics></format>
                <track>
        \(v)
                </track>
              </video>
              <audio>
                <track>
        \(videoAudio)
                </track>
        \(extra)
              </audio>
            </media>
          </sequence>
        </xmeml>

        """
    }

    // MARK: - SRT

    public static func srt(_ captions: [Caption]) -> String {
        func t(_ s: Double) -> String {
            let ms = max(0, Int((s * 1000).rounded()))
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
        }
        return captions.sorted { $0.at < $1.at }.enumerated().map { i, c in
            "\(i + 1)\n\(t(c.at)) --> \(t(c.at + c.duration))\n\(c.text)\n"
        }.joined(separator: "\n")
    }
}
