import Foundation
import Testing

/// Claude Code 플러그인(plugin/)에 넣은 문서·예제 사본이 원본과 같은지 (문서만 고치고 사본을 잊으면 실패)
@Test func pluginCopiesMatchTheDocs() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    for (original, copy) in [("docs/ai-video.md", "plugin/skills/video/reference.md"),
                             ("scripts/demo-storyboard.json", "plugin/skills/video/examples/demo-storyboard.json")] {
        let a = try Data(contentsOf: root.appendingPathComponent(original))
        let b = try Data(contentsOf: root.appendingPathComponent(copy))
        #expect(a == b, "\(copy) is out of date: cp \(original) \(copy)")
    }
}
