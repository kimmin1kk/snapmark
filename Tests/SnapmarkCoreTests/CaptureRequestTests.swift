import CoreGraphics
import Testing
@testable import SnapmarkCore

private func capture(_ args: String...) throws -> CaptureRequest {
    try CaptureRequest.parse(["Snapmark", "--capture"] + args)
}

@Test func captureRequestReadsEachTarget() throws {
    #expect(try capture("--window", "42", "--out", "a.png") == CaptureRequest(target: .window(42), out: "a.png"))
    #expect(try capture("--out", "a.PNG", "--app", "com.apple.TextEdit", "--title", "memo").target
        == .match(WindowQuery(app: "com.apple.TextEdit", title: "memo")))
    // 왼쪽에 둔 보조 화면은 x가 음수
    #expect(try capture("--region", "-1440,0,800.5,600", "--out", "a.png").target
        == .region(CGRect(x: -1440, y: 0, width: 800.5, height: 600)))
}

@Test(arguments: [
    ["--window", "42"],                                          // --out 없음
    ["--out", "a.png"],                                          // 대상 없음
    ["--window", "42", "--out", "a.jpg"],
    ["--window", "x", "--out", "a.png"],
    ["--window", "42", "--pid", "1", "--out", "a.png"],          // 대상 둘
    ["--region", "0,0,100", "--out", "a.png"],
    ["--region", "0,0,x,100", "--out", "a.png"],
    ["--region", "0,0,0,100", "--out", "a.png"],
    ["--window", "--out", "a.png"],                              // 값 없음
    ["--windw", "42", "--out", "a.png"],                         // 오타
    ["--pid", "1", "--pid", "2", "--out", "a.png"],
])
func captureRequestRejects(_ args: [String]) {
    #expect(throws: CommandUsageError.self) { try CaptureRequest.parse(["Snapmark", "--capture"] + args) }
}

@Test func windowQueryNeedsEveryCondition() throws {
    let request = try WindowListRequest.parse(["Snapmark", "--list-windows", "--app", "com.apple.textedit", "--title", "MEMO", "--json"])
    #expect(request.json)
    #expect(request.query.matches(pid: 1, bundleID: "com.apple.TextEdit", title: "My memo"))
    #expect(!request.query.matches(pid: 1, bundleID: "com.apple.TextEdit", title: nil))
    #expect(!request.query.matches(pid: 1, bundleID: nil, title: "My memo"))
    #expect(WindowQuery().matches(pid: 1, bundleID: nil, title: nil))
}
