import AppKit

/// 스크린샷 고정: 찍은 이미지를 다른 창들 위에 떠 있는 작은 창으로 붙여 둔다.
/// 끌어서 옮기고, 스크롤·핀치로 크기를 바꾸고, 더블클릭이나 Esc로 닫는다. 오른쪽 클릭 메뉴에 복사·저장·투명도
@MainActor
enum Pins {
    private static var panels: [PinPanel] = []

    /// frame은 화면 좌표(왼쪽 아래 원점). 없으면 마우스 근처에 띄운다
    static func show(_ image: CGImage, scale: CGFloat, at frame: CGRect? = nil) {
        let size = NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        var rect = frame ?? {
            let mouse = NSEvent.mouseLocation
            return CGRect(x: mouse.x - size.width / 2, y: mouse.y - size.height / 2, width: size.width, height: size.height)
        }()
        // 화면 밖으로 나가지 않게
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(rect) }) ?? NSScreen.main {
            let v = screen.visibleFrame
            rect.size.width = min(rect.width, v.width)
            rect.size.height = min(rect.height, v.height)
            rect.origin.x = min(max(rect.minX, v.minX), v.maxX - rect.width)
            rect.origin.y = min(max(rect.minY, v.minY), v.maxY - rect.height)
        }
        let panel = PinPanel(image: image, scale: scale, frame: rect)
        panels.append(panel)
        panel.onClose = { [weak panel] in panels.removeAll { $0 === panel } }
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    /// 기록에 남은 PNG를 고정한다 (PNG에 담긴 DPI로 화면 크기를 되살린다)
    static func show(pngAt url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url), let rep = NSBitmapImageRep(data: data),
              let cg = rep.cgImage, rep.size.width > 0 else { return false }
        show(cg, scale: CGFloat(cg.width) / rep.size.width)
        return true
    }
}

private final class PinPanel: NSPanel {
    let image: CGImage
    let scale: CGFloat
    var onClose: (() -> Void)?
    private var zoom: CGFloat = 1
    private let natural: NSSize

    init(image: CGImage, scale: CGFloat, frame: CGRect) {
        self.image = image
        self.scale = scale
        self.natural = NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        hasShadow = true
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        backgroundColor = .clear
        zoom = frame.width / natural.width
        let view = PinView(frame: CGRect(origin: .zero, size: frame.size))
        view.panel = self
        contentView = view
    }

    override var canBecomeKey: Bool { true }

    override func close() {
        super.close()
        onClose?()
    }

    /// 왼쪽 위를 고정한 채 크기를 바꾼다
    func setZoom(_ z: CGFloat) {
        zoom = min(max(z, 0.1), 4)
        let size = NSSize(width: max(24, natural.width * zoom), height: max(24, natural.height * zoom))
        let top = frame.maxY
        setFrame(CGRect(x: frame.minX, y: top - size.height, width: size.width, height: size.height), display: true)
    }

    func zoomBy(_ factor: CGFloat) { setZoom(zoom * factor) }
    func actualSize() { setZoom(1) }

    func copy() {
        Output.copy(image, scale: scale)
    }

    func save() {
        do {
            let url = try Output.save(image, scale: scale)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    func setOpacity(_ a: CGFloat) { alphaValue = a }
}

private final class PinView: NSView {
    weak var panel: PinPanel?

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let panel, let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.interpolationQuality = .high
        ctx.draw(panel.image, in: bounds)
        // 화면과 구분되게 얇은 테두리
        NSColor.controlAccentColor.withAlphaComponent(0.8).setStroke()
        let border = NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1
        border.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { panel?.close(); return }
        super.mouseDown(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 120 : event.scrollingDeltaY / 10
        guard dy != 0 else { return }
        panel?.zoomBy(1 + max(min(dy, 0.5), -0.5))
    }

    override func magnify(with event: NSEvent) {
        panel?.zoomBy(1 + event.magnification)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { panel?.close(); return } // Esc
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command), let key = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        switch key {
        case "c": panel?.copy()
        case "s": panel?.save()
        case "w": panel?.close()
        case "0": panel?.actualSize()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        func add(_ title: String, _ key: String = "", _ action: @escaping () -> Void) -> NSMenuItem {
            let item = ClosureMenuItem(title: title, keyEquivalent: key, action: action)
            menu.addItem(item)
            return item
        }
        _ = add(L("복사", "Copy"), "c") { [weak self] in self?.panel?.copy() }
        _ = add(L("파일로 저장", "Save to File"), "s") { [weak self] in self?.panel?.save() }
        _ = add(L("원래 크기", "Actual Size"), "0") { [weak self] in self?.panel?.actualSize() }
        menu.addItem(.separator())
        let current = panel?.alphaValue ?? 1
        for a in [1.0, 0.8, 0.6, 0.4] {
            let item = add(L("투명도 \(Int(a * 100))%", "Opacity \(Int(a * 100))%")) { [weak self] in self?.panel?.setOpacity(a) }
            item.state = abs(current - a) < 0.01 ? .on : .off
        }
        menu.addItem(.separator())
        _ = add(L("닫기", "Close"), "w") { [weak self] in self?.panel?.close() }
        return menu
    }
}

/// 누르면 클로저를 부르는 메뉴 항목
private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, keyEquivalent: String, action: @escaping () -> Void) {
        handler = action
        super.init(title: title, action: #selector(run), keyEquivalent: keyEquivalent)
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func run() { handler() }
}
