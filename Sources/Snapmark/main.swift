import AppKit

// 개발용: Snapmark --render-check <녹화 폴더>  (README의 개발 항목 참고)
let args = CommandLine.arguments
// 다시 그리는 커서는 맥 시스템 화살표로 (화면 있는 실행과 --export 모두)
SystemCursor.install()
if let i = args.firstIndex(of: "--render-check"), i + 1 < args.count {
    guard #available(macOS 26.0, *) else {
        print("--render-check needs macOS 26")
        exit(1)
    }
    let folder = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    Task {
        exit(await RenderCheck.run(folder: folder))
    }
    dispatchMain()
}

// Snapmark --export <편집 폴더> [--format mp4|hevc|gif] [--resolution original|1080p|720p] [--out <파일>]
if args.contains("--export") {
    guard #available(macOS 26.0, *) else {
        print("--export needs macOS 26")
        exit(1)
    }
    Task { @MainActor in exit(await ProjectExport.run(args: args)) }
    dispatchMain()
}

// Snapmark --captions <편집 폴더> [--lang en-US|ko-KR]
if args.contains("--captions") {
    guard #available(macOS 26.0, *) else {
        print("--captions needs macOS 26")
        exit(1)
    }
    Task { @MainActor in exit(await ProjectCaptions.run(args: args)) }
    dispatchMain()
}

// Snapmark --handoff <편집 폴더> [--out <폴더>]: 다른 편집 툴로 넘길 파일과 타임라인
if args.contains("--handoff") {
    guard #available(macOS 26.0, *) else {
        print("--handoff needs macOS 26")
        exit(1)
    }
    Task { @MainActor in exit(await Handoff.run(args: args)) }
    dispatchMain()
}

// Snapmark --step-guide <편집 폴더> [--out <폴더>]: 클릭마다 화면과 설명을 남긴 Markdown·PDF
if args.contains("--step-guide") {
    guard #available(macOS 26.0, *) else {
        print("--step-guide needs macOS 26")
        exit(1)
    }
    Task { @MainActor in exit(await StepGuideExport.run(args: args)) }
    dispatchMain()
}

// Snapmark --list-windows [--app <번들 ID>] [--pid <PID>] [--title <글자>] [--json]
if args.contains("--list-windows") {
    Task { exit(await CaptureCommand.list(args: args)) }
    dispatchMain()
}

// Snapmark --capture (--window <번호> | --app/--pid/--title … | --region x,y,w,h) --out <파일.png>: 스틸 한 장
if args.contains("--capture") {
    Task { exit(await CaptureCommand.capture(args: args)) }
    dispatchMain()
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    // 개발용: Snapmark --storyboard <콘티.json>  (콘티대로 찍고 편집해 내보낸 뒤 끝낸다)
    if let i = args.firstIndex(of: "--storyboard"), i + 1 < args.count {
        delegate.storyboardToRun = URL(fileURLWithPath: args[i + 1])
    }
    // 개발용: Snapmark --open <녹화 폴더>  (실행하자마자 그 녹화를 편집기로 연다)
    if let i = args.firstIndex(of: "--open"), i + 1 < args.count {
        delegate.folderToOpen = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    }
    app.delegate = delegate
    // Dock 아이콘 없이 메뉴 막대에만 뜬다
    app.setActivationPolicy(.accessory)
    app.run()
}
