import Foundation
import Testing
@testable import SnapmarkCore

@Suite struct InterchangeTests {
    let video = [
        Interchange.Item(name: "001 A1 & intro", url: URL(fileURLWithPath: "/tmp/h/media/001.mov"), offset: 0, duration: 3.0, hasVideo: true, hasAudio: true),
        Interchange.Item(name: "002 B1", url: URL(fileURLWithPath: "/tmp/h/media/002.mov"), offset: 3.0, duration: 2.5, hasVideo: true, hasAudio: false),
        Interchange.Item(name: "003 C1", url: URL(fileURLWithPath: "/tmp/h/media/003.mov"), offset: 6.0, duration: 1.0, hasVideo: true, hasAudio: false),
    ]
    let audio = [Interchange.Item(name: "music", url: URL(fileURLWithPath: "/tmp/h/audio/music.m4a"), offset: 0.5, duration: 6.0, hasVideo: false, hasAudio: true)]

    @Test func fcpxmlIsWellFormedAndFrameAligned() throws {
        let x = Interchange.fcpxml(title: "Demo", width: 1920, height: 1080, video: video, audio: audio)
        let doc = try XMLDocument(xmlString: x, options: [])
        let clips = try doc.nodes(forXPath: "//spine/asset-clip")
        #expect(clips.count == 3)
        // 2.5초 클립 다음 0.5초 빈자리가 gap으로 들어간다
        let gaps = try doc.nodes(forXPath: "//spine/gap") as! [XMLElement]
        #expect(gaps.count == 1)
        #expect(gaps[0].attribute(forName: "offset")?.stringValue == "16500/3000s")
        #expect(gaps[0].attribute(forName: "duration")?.stringValue == "1500/3000s")
        // 음악은 첫 클립에 연결된다 (클립 안 0.5초, 아래 줄)
        let music = try doc.nodes(forXPath: "//spine/asset-clip[1]/asset-clip") as! [XMLElement]
        #expect(music.count == 1)
        #expect(music[0].attribute(forName: "lane")?.stringValue == "-1")
        #expect(music[0].attribute(forName: "offset")?.stringValue == "1500/3000s")
        // 이름의 &가 escape 되었다
        #expect(x.contains("001 A1 &amp; intro"))
        #expect(try doc.nodes(forXPath: "//media-rep").count == 4)
    }

    @Test func xmemlPlacesClipsInFrames() throws {
        let x = Interchange.xmeml(title: "Demo", width: 1920, height: 1080, video: video, audio: audio)
        let doc = try XMLDocument(xmlString: x, options: [])
        let starts = try doc.nodes(forXPath: "//video/track/clipitem/start").map { $0.stringValue ?? "" }
        let ends = try doc.nodes(forXPath: "//video/track/clipitem/end").map { $0.stringValue ?? "" }
        #expect(starts == ["0", "90", "180"])
        #expect(ends == ["90", "165", "210"])
        // 첫 영상 클립의 소리 + 음악 트랙
        #expect(try doc.nodes(forXPath: "//audio/track").count == 2)
        #expect(try doc.nodes(forXPath: "//sequence/duration").first?.stringValue == "210")
    }

    @Test func srtTimes() {
        let s = Interchange.srt([.init(text: "second", at: 62.5, duration: 1.25), .init(text: "first", at: 0, duration: 2)])
        #expect(s.hasPrefix("1\n00:00:00,000 --> 00:00:02,000\nfirst\n"))
        #expect(s.contains("2\n00:01:02,500 --> 00:01:03,750\nsecond\n"))
    }
}
