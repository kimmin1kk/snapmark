import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    // Dock 아이콘 없이 메뉴 막대에만 뜬다
    app.setActivationPolicy(.accessory)
    app.run()
}
