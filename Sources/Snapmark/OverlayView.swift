import AppKit
import SnapmarkCore

/// 화면 한 장 위에서 영역 고르기 → 그 자리에서 주석 → 복사/저장까지 하는 뷰
/// 좌표는 디스플레이 로컬, y 아래 포인트 (isFlipped)
@MainActor
final class OverlayView: NSView, NSTextFieldDelegate {
    enum Phase { case choosing, selecting, editing }

    private enum Drag {
        case none
        /// 클릭인지 드래그인지 아직 모름 (클릭이면 창 캡처)
        case pending(start: CGPoint)
        case area(start: CGPoint)
        case annotate(start: CGPoint)
        case move(start: CGPoint, original: CGRect)
    }

    private enum Item: Equatable {
        case tool(Tool), color(Int), picker, size, undo, save, copy, close
    }

    weak var session: CaptureSession?
    let shot: DisplayShot
    /// 디스플레이 로컬 좌표, 앞쪽 창부터
    private let windows: [WindowEntry]
    /// 화면을 그리고 잘라 내는 바탕 이미지. 창을 클릭하면 그 창만 따로 찍은 이미지를 덮어쓴다
    private var base: CGImage

    var isActive = true { didSet { needsDisplay = true } }
    private var phase: Phase = .choosing
    private var hoverWindow: WindowEntry?
    private var hoverRect: CGRect?
    /// 창 클릭 뒤 창 이미지를 받아 오는 중이면 true (그동안은 복사·저장을 미룬다)
    private var windowLoading = false
    private var pendingFinish: CaptureSession.Finish?
    private var selection: CGRect?
    private var annotations: [Annotation] = []
    private var redoStack: [Annotation] = []
    private var tool: Tool?
    /// 지금 색. 마지막에 고른 색을 다음 캡처에도 쓴다
    private var color: RGBA = ColorMemory.last { didSet { ColorMemory.last = color } }
    private var drag: Drag = .none
    private var draft: Annotation?
    private var textField: NSTextField?
    private var textOrigin: CGPoint = .zero
    // 입력을 시작할 때의 글자 크기와 색 (입력 중에 바꿔도 칸과 결과가 어긋나지 않게)
    private var textFontSize: CGFloat = 20
    private var textColor: RGBA = .red

    private var strokeLevel = SizeLevels.defaultLevel
    private var textLevel = SizeLevels.defaultLevel
    private var mosaicLevel = SizeLevels.defaultLevel
    private var scrollAccumulator: CGFloat = 0

    private var lineWidth: CGFloat { SizeLevels.lineWidths[strokeLevel] }
    private var fontSize: CGFloat { SizeLevels.fontSizes[textLevel] }
    private var mosaicBlock: CGFloat { SizeLevels.mosaicBlocks[mosaicLevel] }

    /// 지금 도구에 해당하는 크기 단계 (0...3)
    private var currentLevel: Int {
        get {
            switch SizeLevels.kind(for: tool) {
            case .stroke: return strokeLevel
            case .text: return textLevel
            case .mosaic: return mosaicLevel
            }
        }
        set {
            let v = SizeLevels.clamp(newValue)
            switch SizeLevels.kind(for: tool) {
            case .stroke: strokeLevel = v
            case .text: textLevel = v
            case .mosaic: mosaicLevel = v
            }
        }
    }

    init(frame: CGRect, shot: DisplayShot, windowRects: [WindowEntry]) {
        self.shot = shot
        self.windows = windowRects
        self.base = shot.image
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate], owner: self))
    }

    override func cursorUpdate(with event: NSEvent) { updateCursor(at: point(event)) }

    // MARK: - 마우스

    private func point(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    func updateHover(at p: CGPoint) {
        guard phase == .choosing, isActive else { return }
        hoverWindow = windows.first { $0.frame.contains(p) }
        hoverRect = hoverWindow.map { $0.frame.intersection(bounds) } ?? bounds
        needsDisplay = true
    }

    func clearHover() {
        guard hoverRect != nil else { return }
        hoverRect = nil
        hoverWindow = nil
        needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) {
        let p = point(event)
        session?.hoverMoved(to: self)
        updateHover(at: p)
        updateCursor(at: p)
        if phase == .editing { needsDisplay = true } // 도구막대 호버 표시
    }

    private func updateCursor(at p: CGPoint) {
        if phase == .editing, toolbarHit(p) != nil {
            NSCursor.arrow.set()
        } else if phase == .editing, tool == nil, selection?.contains(p) == true {
            NSCursor.openHand.set()
        } else if phase == .editing, tool == .text, selection?.contains(p) == true {
            NSCursor.iBeam.set()
        } else {
            NSCursor.crosshair.set()
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard isActive else { return }
        let p = point(event)
        commitText()

        if phase == .editing, let item = toolbarHit(p) {
            perform(item)
            return
        }

        switch phase {
        case .choosing, .selecting:
            session?.claim(self)
            drag = .pending(start: p)

        case .editing:
            guard let sel = selection else { return }
            if event.clickCount == 2, tool == nil, sel.contains(p) {
                finish(.copy)
                return
            }
            if let tool {
                guard sel.contains(p) else { return }
                if tool == .text {
                    beginText(at: p)
                } else {
                    drag = .annotate(start: p)
                }
            } else if sel.contains(p) {
                drag = .move(start: p, original: sel)
                NSCursor.closedHand.set()
            } else if annotations.isEmpty {
                // 주석이 없으면 영역을 새로 고를 수 있다
                phase = .choosing
                selection = nil
                drag = .pending(start: p)
            }
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard isActive else { return }
        let p = Geometry.clamp(point(event), to: bounds)
        let shift = event.modifierFlags.contains(.shift)

        switch drag {
        case .none:
            return
        case .pending(let start):
            guard hypot(p.x - start.x, p.y - start.y) > 4 else { return }
            drag = .area(start: start)
            phase = .selecting
            hoverRect = nil
            selection = Geometry.rect(from: start, to: p)
        case .area(let start):
            let end = shift ? Geometry.clamp(Geometry.constrained(from: start, to: p, tool: .rectangle), to: bounds) : p
            selection = Geometry.rect(from: start, to: end)
        case .annotate(let start):
            guard let tool, let sel = selection else { return }
            var end = Geometry.clamp(p, to: sel)
            if shift { end = Geometry.clamp(Geometry.constrained(from: start, to: end, tool: tool), to: sel) }
            draft = Annotation.make(tool: tool, from: start, to: end, color: color, lineWidth: lineWidth, mosaicBlock: mosaicBlock)
        case .move(let start, let original):
            var moved = original.offsetBy(dx: p.x - start.x, dy: p.y - start.y)
            moved.origin.x = min(max(moved.minX, 0), bounds.width - moved.width)
            moved.origin.y = min(max(moved.minY, 0), bounds.height - moved.height)
            selection = moved
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard isActive else { return }
        switch drag {
        case .none:
            break
        case .pending:
            // 클릭 = 커서 아래 창 (창이 없으면 화면 전체)
            selection = hoverRect ?? bounds
            if let window = hoverWindow { isolate(window) }
            hoverRect = nil
            hoverWindow = nil
            phase = .editing
        case .area:
            if let sel = selection, sel.width >= 4, sel.height >= 4 {
                phase = .editing
            } else {
                selection = nil
                phase = .choosing
                updateHover(at: point(event))
            }
        case .annotate:
            if let d = draft, d.isMeaningful {
                annotations.append(d)
                redoStack.removeAll()
            }
        case .move:
            break
        }
        drag = .none
        draft = nil
        updateCursor(at: point(event))
        needsDisplay = true
    }

    override func rightMouseDown(with event: NSEvent) {
        session?.cancel()
    }

    /// 스크롤로 지금 도구의 굵기·글자 크기·모자이크 세기를 바꾼다
    override func scrollWheel(with event: NSEvent) {
        guard phase == .editing else { return }
        scrollAccumulator += event.scrollingDeltaY
        let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 24 : 1
        if abs(scrollAccumulator) >= threshold {
            currentLevel += scrollAccumulator > 0 ? 1 : -1
            scrollAccumulator = 0
            needsDisplay = true
        }
    }

    /// 클릭한 창만 따로 찍어 바탕에 덮는다. 위를 가리던 다른 창이 사라진다
    private func isolate(_ window: WindowEntry) {
        windowLoading = true
        Task { @MainActor [weak self] in
            let image = try? await Capturer.captureWindow(id: window.id)
            guard let self else { return }
            if let image, let merged = Renderer.composite(base: self.base, window: image, windowFrame: window.frame, scale: self.shot.scale) {
                self.base = merged
            }
            self.windowLoading = false
            self.needsDisplay = true
            if let how = self.pendingFinish {
                self.pendingFinish = nil
                self.finish(how)
            }
        }
    }

    // MARK: - 키보드

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case 53: // Esc
            session?.cancel()
            return
        case 36, 76: // Return, Enter
            if phase == .editing { finish(.copy) }
            return
        default:
            break
        }
        guard phase == .editing, let key = event.charactersIgnoringModifiers?.lowercased() else { return }
        if let t = Tool.forShortcut(key) {
            tool = (tool == t) ? nil : t
        } else if key == "[" {
            currentLevel -= 1
        } else if key == "]" {
            currentLevel += 1
        } else if key == "c" {
            openColorPanel()
        } else if let n = Int(key), (1...RGBA.palette.count).contains(n) {
            color = RGBA.palette[n - 1]
        }
        needsDisplay = true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard textField == nil, phase == .editing, event.modifierFlags.contains(.command),
              let key = event.charactersIgnoringModifiers?.lowercased()
        else { return super.performKeyEquivalent(with: event) }
        switch key {
        case "z":
            event.modifierFlags.contains(.shift) ? redo() : undo()
        case "c":
            finish(.copy)
        case "s":
            finish(.save)
        case "w":
            session?.cancel()
        default:
            return super.performKeyEquivalent(with: event)
        }
        return true
    }

    // MARK: - 동작

    private func perform(_ item: Item) {
        switch item {
        case .tool(let t): tool = (tool == t) ? nil : t
        case .color(let i): color = RGBA.palette[i]
        case .picker: openColorPanel()
        case .size: currentLevel = (currentLevel + 1) % SizeLevels.count
        case .undo: undo()
        case .save: finish(.save)
        case .copy: finish(.copy)
        case .close: session?.cancel()
        }
        needsDisplay = true
    }

    private func undo() {
        guard let last = annotations.popLast() else { return }
        redoStack.append(last)
        needsDisplay = true
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        annotations.append(next)
        needsDisplay = true
    }

    private func finish(_ how: CaptureSession.Finish) {
        commitText()
        if windowLoading {
            // 창 이미지가 아직 안 왔으면 오면 바로 끝낸다
            pendingFinish = how
            return
        }
        guard let sel = selection,
              let image = Renderer.export(base: base, scale: shot.scale, selection: sel, annotations: annotations)
        else {
            session?.cancel()
            return
        }
        session?.complete(image, scale: shot.scale, how: how)
    }

    // MARK: - 텍스트

    private func beginText(at p: CGPoint) {
        let field = NSTextField(string: "")
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = Renderer.font(size: fontSize) as NSFont
        field.textColor = NSColor(cgColor: color.cgColor)
        field.delegate = self
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        // NSTextField는 글자를 왼쪽으로 2pt 들여 그린다. 저장 이미지와 위치를 맞추려고 그만큼 당긴다
        field.frame = CGRect(x: p.x - 2, y: p.y, width: 60, height: Renderer.lineHeight(fontSize: fontSize) + 2)
        addSubview(field)
        window?.makeFirstResponder(field)
        textField = field
        textOrigin = p
        textFontSize = fontSize
        textColor = color
    }

    private func commitText() {
        guard let field = textField else { return }
        textField = nil
        let text = field.stringValue
        field.delegate = nil
        field.removeFromSuperview()
        let a = Annotation(shape: .text(text, origin: textOrigin), color: textColor, lineWidth: lineWidth, fontSize: textFontSize)
        if a.isMeaningful {
            annotations.append(a)
            redoStack.removeAll()
        }
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    private func cancelText() {
        textField?.delegate = nil
        textField?.removeFromSuperview()
        textField = nil
        window?.makeFirstResponder(self)
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let field = textField, let sel = selection else { return }
        let width = (field.attributedStringValue.size().width + 12).rounded(.up)
        field.frame.size.width = min(max(60, width), max(60, sel.maxX - field.frame.minX))
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.insertNewline(_:)) {
            commitText()
            return true
        }
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            cancelText()
            return true
        }
        return false
    }

    // MARK: - 도구막대

    private static let toolSymbols: [Tool: String] = [
        .rectangle: "rectangle", .ellipse: "circle", .arrow: "arrow.up.right",
        .line: "line.diagonal", .mosaic: "checkerboard.rectangle", .text: "textformat",
    ]

    private static let toolNames: [Tool: String] = [
        .rectangle: "사각형", .ellipse: "원", .arrow: "화살표", .line: "선", .mosaic: "모자이크", .text: "텍스트",
    ]

    private let button: CGFloat = 30
    private let gap: CGFloat = 2
    private let pad: CGFloat = 6
    private let separator: CGFloat = 11

    /// 도구막대 안의 항목과 위치. 선택 영역 아래 오른쪽에 붙이고, 자리가 없으면 위, 그것도 없으면 안쪽
    private func toolbarLayout() -> (frame: CGRect, items: [(Item, CGRect)])? {
        guard phase == .editing, let sel = selection else { return nil }
        let groups: [[Item]] = [
            Tool.allCases.map { .tool($0) },
            RGBA.palette.indices.map { .color($0) } + [.picker, .size],
            [.undo, .close, .save, .copy],
        ]
        var width = pad * 2
        for (i, g) in groups.enumerated() {
            width += CGFloat(g.count) * button + CGFloat(g.count - 1) * gap
            if i < groups.count - 1 { width += separator }
        }
        let height = button + pad * 2

        var x = sel.maxX - width
        x = min(max(x, 6), bounds.width - width - 6)
        var y = sel.maxY + 8
        if y + height > bounds.maxY - 6 { y = sel.minY - 8 - height }
        if y < 6 { y = sel.maxY - height - 8 }
        let frame = CGRect(x: x, y: y, width: width, height: height)

        var items: [(Item, CGRect)] = []
        var cx = frame.minX + pad
        for (i, g) in groups.enumerated() {
            for (j, item) in g.enumerated() {
                items.append((item, CGRect(x: cx, y: frame.minY + pad, width: button, height: button)))
                cx += button + (j < g.count - 1 ? gap : 0)
            }
            if i < groups.count - 1 { cx += separator }
        }
        return (frame, items)
    }

    private func toolbarHit(_ p: CGPoint) -> Item? {
        guard let layout = toolbarLayout(), layout.frame.contains(p) else { return nil }
        return layout.items.first { $0.1.contains(p) }?.0
    }

    private func drawToolbar() {
        guard let layout = toolbarLayout() else { return }
        let mouse = window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) }

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 10
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        NSColor(white: 0.98, alpha: 1).setFill()
        NSBezierPath(roundedRect: layout.frame, xRadius: 9, yRadius: 9).fill()
        NSGraphicsContext.restoreGraphicsState()

        for (item, rect) in layout.items {
            let hovered = mouse.map { rect.contains($0) } ?? false
            let selected: Bool
            switch item {
            case .tool(let t): selected = (t == tool)
            default: selected = false
            }
            if selected {
                NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
                NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6).fill()
            } else if hovered {
                NSColor.black.withAlphaComponent(0.07).setFill()
                NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6).fill()
            }

            switch item {
            case .tool(let t):
                drawSymbol(Self.toolSymbols[t]!, in: rect, tint: selected ? .controlAccentColor : NSColor(white: 0.2, alpha: 1))
            case .color(let i):
                let dot = rect.insetBy(dx: 8, dy: 8)
                NSColor(cgColor: RGBA.palette[i].cgColor)?.setFill()
                let path = NSBezierPath(ovalIn: dot)
                path.fill()
                NSColor.black.withAlphaComponent(0.2).setStroke()
                path.lineWidth = 1
                path.stroke()
                if RGBA.palette[i] == color {
                    let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 4, dy: 4))
                    ring.lineWidth = 2
                    NSColor(white: 0.25, alpha: 1).setStroke()
                    ring.stroke()
                }
            case .picker:
                drawPickerButton(in: rect)
            case .size:
                drawSizeMeter(in: rect)
            case .undo:
                let enabled = !annotations.isEmpty
                drawSymbol("arrow.uturn.backward", in: rect, tint: NSColor(white: enabled ? 0.2 : 0.7, alpha: 1))
            case .close:
                drawSymbol("xmark", in: rect, tint: NSColor(white: 0.2, alpha: 1))
            case .save:
                drawSymbol("square.and.arrow.down", in: rect, tint: NSColor(white: 0.2, alpha: 1))
            case .copy:
                drawSymbol("checkmark", in: rect, tint: .controlAccentColor)
            }
        }

        // 호버한 버튼 이름과 단축키
        if let mouse, let (item, rect) = layout.items.first(where: { $0.1.contains(mouse) }) {
            drawTip(tip(for: item), below: rect, toolbar: layout.frame)
        }
    }

    private func tip(for item: Item) -> String {
        switch item {
        case .tool(let t): return "\(Self.toolNames[t]!)  \(t.shortcut.uppercased())"
        case .color(let i): return "색  \(i + 1)"
        case .picker: return "색 고르기 (색상환·스포이드)  C"
        case .size:
            let name: String
            switch SizeLevels.kind(for: tool) {
            case .stroke: name = "굵기"
            case .text: name = "글자 크기"
            case .mosaic: name = "모자이크 세기"
            }
            return "\(name) \(currentLevel + 1)/\(SizeLevels.count)  [ ] · 스크롤"
        case .undo: return "실행 취소  ⌘Z"
        case .close: return "취소  Esc"
        case .save: return "파일로 저장  ⌘S"
        case .copy: return "클립보드에 복사  ↩"
        }
    }

    /// 색 고르기 버튼: 무지개 고리. 팔레트 밖의 색을 쓰는 중이면 가운데에 그 색을 채우고 테두리를 두른다
    private func drawPickerButton(in rect: CGRect) {
        let ring = rect.insetBy(dx: 7, dy: 7)
        let center = CGPoint(x: ring.midX, y: ring.midY)
        let radius = ring.width / 2
        let segments = 24
        for i in 0..<segments {
            let start = CGFloat(i) / CGFloat(segments) * 360
            let path = NSBezierPath()
            path.appendArc(withCenter: center, radius: radius - 2, startAngle: start, endAngle: start + 360 / CGFloat(segments) + 1)
            path.lineWidth = 4
            NSColor(hue: CGFloat(i) / CGFloat(segments), saturation: 0.85, brightness: 0.95, alpha: 1).setStroke()
            path.stroke()
        }
        let custom = !RGBA.palette.contains(color)
        if custom {
            NSColor(cgColor: color.cgColor)?.setFill()
            NSBezierPath(ovalIn: ring.insetBy(dx: 4.5, dy: 4.5)).fill()
            let outer = NSBezierPath(ovalIn: rect.insetBy(dx: 4, dy: 4))
            outer.lineWidth = 2
            NSColor(white: 0.25, alpha: 1).setStroke()
            outer.stroke()
        }
    }

    // MARK: - 색상 패널

    /// macOS 기본 색상 패널. 오버레이보다 위에 띄운다
    private func openColorPanel() {
        commitText()
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.color = NSColor(cgColor: color.cgColor) ?? .systemRed
        panel.setTarget(self)
        panel.setAction(#selector(colorPanelChanged(_:)))
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    @objc private func colorPanelChanged(_ sender: NSColorPanel) {
        guard let rgba = RGBA(sender.color) else { return }
        color = rgba
        needsDisplay = true
    }

    /// 크기 버튼: 커지는 점 네 개, 지금 단계까지 진하게
    private func drawSizeMeter(in rect: CGRect) {
        let sizes: [CGFloat] = [3, 4.5, 6, 8]
        let spacing: CGFloat = 1.5
        let total = sizes.reduce(0, +) + spacing * CGFloat(sizes.count - 1)
        var x = rect.midX - total / 2
        for (i, d) in sizes.enumerated() {
            let dot = CGRect(x: x, y: rect.midY - d / 2, width: d, height: d)
            NSColor(white: i <= currentLevel ? 0.2 : 0.78, alpha: 1).setFill()
            NSBezierPath(ovalIn: dot).fill()
            x += d + spacing
        }
    }

    private func drawSymbol(_ name: String, in rect: CGRect, tint: NSColor) {
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [tint]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { return }
        let size = image.size
        let target = CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
        image.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private func drawTip(_ text: String, below rect: CGRect, toolbar: CGRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        var box = CGRect(x: rect.midX - size.width / 2 - 6, y: toolbar.maxY + 4, width: size.width + 12, height: size.height + 4)
        if box.maxY > bounds.maxY - 2 { box.origin.y = toolbar.minY - 4 - box.height }
        box.origin.x = min(max(box.minX, 2), bounds.width - box.width - 2)
        NSColor.black.withAlphaComponent(0.8).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        (text as NSString).draw(at: CGPoint(x: box.minX + 6, y: box.minY + 2), withAttributes: attrs)
    }

    // MARK: - 그리기

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        Renderer.drawUpright(base, in: bounds, ctx: ctx)

        let dim = NSColor.black.withAlphaComponent(0.4)
        guard isActive else {
            dim.setFill()
            bounds.fill()
            return
        }

        let focus: CGRect? = (phase == .choosing) ? hoverRect : selection
        // 초점 영역만 밝게 두고 나머지는 어둡게
        let shade = NSBezierPath(rect: bounds)
        if let focus { shade.append(NSBezierPath(rect: focus)) }
        shade.windingRule = .evenOdd
        dim.setFill()
        shade.fill()

        guard let focus else { return }

        if phase != .choosing {
            ctx.saveGState()
            ctx.clip(to: focus)
            for a in annotations { Renderer.draw(a, ctx: ctx, base: base, baseScale: shot.scale) }
            if let draft { Renderer.draw(draft, ctx: ctx, base: base, baseScale: shot.scale) }
            ctx.restoreGState()
        }

        let border = NSBezierPath(rect: focus.insetBy(dx: -1, dy: -1))
        border.lineWidth = 2
        NSColor.controlAccentColor.setStroke()
        border.stroke()

        drawSizeLabel(for: focus)
        drawToolbar()
    }

    private func drawSizeLabel(for rect: CGRect) {
        let text = "\(Int((rect.width * shot.scale).rounded())) × \(Int((rect.height * shot.scale).rounded()))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        var box = CGRect(x: rect.minX, y: rect.minY - size.height - 8, width: size.width + 10, height: size.height + 4)
        if box.minY < 2 { box.origin.y = rect.minY + 4; box.origin.x = rect.minX + 4 }
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        (text as NSString).draw(at: CGPoint(x: box.minX + 5, y: box.minY + 2), withAttributes: attrs)
    }
}
