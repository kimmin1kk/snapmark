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
        /// 이미 그린 주석을 끌어 옮기는 중 (before는 실행 취소용 원래 상태)
        case moveAnnotation(index: Int, start: CGPoint, original: Annotation, before: [Annotation])
        /// 선택 영역 테두리 손잡이를 끄는 중
        case resize(handle: Geometry.Handle, original: CGRect)
        /// 고른 상자 도형(사각형·원·모자이크)의 손잡이를 끄는 중
        case resizeAnnotation(index: Int, handle: Geometry.Handle, original: CGRect, before: [Annotation])
        /// 툴바 아래 크기 슬라이더를 끄는 중
        case slider
    }

    private enum Item: Equatable {
        case tool(Tool), color(Int), picker, undo, scroll, pin, save, copy, close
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
    /// 실행 취소·다시 실행: 바뀌기 전의 주석 목록을 통째로 쌓는다 (그리기, 옮기기, 지우기, 색·크기 바꾸기 모두)
    private var undoStack: [[Annotation]] = []
    private var redoStack: [[Annotation]] = []
    /// 도구 없이 클릭해 고른 주석. 고르면 색·크기·서체를 바꾸면 그 주석에 적용되고 ⌫로 지운다
    private var selectedIndex: Int? { didSet { if selectedIndex != oldValue { propertyUndoPushed = false; justDrawn = false } } }
    /// 방금 그려서 저절로 고른 상태 (Esc는 고르기를 풀지 않고 예전처럼 캡처를 닫는다)
    private var justDrawn = false
    /// 고른 주석의 색·크기를 바꿀 때 실행 취소 기록은 한 번만 남긴다 (슬라이더를 끌 때 수십 개 쌓이지 않게)
    private var propertyUndoPushed = false
    private var tool: Tool?
    /// 지금 색. 마지막에 고른 색을 다음 캡처에도 쓴다
    private var color: RGBA = ColorMemory.last {
        didSet { ColorMemory.last = color; syncTextField(); applyToSelected { $0.color = color } }
    }
    private var drag: Drag = .none
    private var draft: Annotation?
    private var textField: NSTextField?
    private var textOrigin: CGPoint = .zero
    // 입력을 시작할 때의 글자 크기와 색 (입력 중에 바꿔도 칸과 결과가 어긋나지 않게)
    private var textFontSize: CGFloat = 20
    private var textColor: RGBA = .red
    private var textFontName: String?
    /// 이미 적은 텍스트를 고치는 중이면 그 주석의 원래 자리와 내용 (취소하면 되돌린다)
    private var editingTextIndex: Int?
    private var editingTextOriginal: Annotation?
    /// 텍스트 서체. 마지막에 고른 서체를 다음 캡처에도 쓴다
    private var fontName: String? = FontMemory.last {
        didSet {
            FontMemory.last = fontName
            syncTextField()
            applyToSelected { if case .text = $0.shape { $0.fontName = fontName } }
        }
    }
    /// 툴바에 붙는 서체 목록이 열려 있으면 true
    private var fontListOpen = false
    /// 자주 쓰는 색 6칸. 칸을 오른쪽 클릭해 바꾸고, 바꾼 색은 기억한다
    private var palette: [RGBA] = PaletteMemory.colors
    /// 색상 패널로 바꾸고 있는 칸 (nil이면 패널은 지금 색만 바꾼다)
    private var editingPaletteSlot: Int?

    /// 도구 종류별 크기 (선 굵기, 글자 크기, 모자이크 칸). 마지막 값을 기억한다
    private var sizes: [Sizes.Kind: CGFloat] = SizeMemory.load()
    private var scrollAccumulator: CGFloat = 0

    private func size(_ kind: Sizes.Kind) -> CGFloat {
        Sizes.range(for: kind).clamp(sizes[kind] ?? Sizes.range(for: kind).defaultValue)
    }

    private var lineWidth: CGFloat { size(.stroke) }
    private var fontSize: CGFloat { size(.text) }
    private var mosaicBlock: CGFloat { size(.mosaic) }

    /// 크기 슬라이더가 다루는 도구: 고른 주석이 있으면 그 주석의 도구, 없으면 지금 도구
    private var sizeTool: Tool? { selectedAnnotation?.tool ?? tool }

    private var selectedAnnotation: Annotation? {
        guard let i = selectedIndex, annotations.indices.contains(i) else { return nil }
        return annotations[i]
    }

    /// 지금 도구(또는 고른 주석)에 해당하는 크기
    private var currentSize: CGFloat {
        get { size(Sizes.kind(for: sizeTool)) }
        set {
            let kind = Sizes.kind(for: sizeTool)
            let value = Sizes.range(for: kind).clamp(newValue)
            sizes[kind] = value
            SizeMemory.save(sizes)
            needsDisplay = true
            if kind == .text { syncTextField() }
            applyToSelected { $0.size = value }
        }
    }

    private var currentStep: CGFloat { Sizes.range(for: Sizes.kind(for: sizeTool)).step }

    /// 고른 주석을 바꾼다. 처음 바꿀 때만 실행 취소 기록을 남긴다
    private func applyToSelected(_ change: (inout Annotation) -> Void) {
        guard let i = selectedIndex, annotations.indices.contains(i) else { return }
        var a = annotations[i]
        change(&a)
        guard a != annotations[i] else { return }
        if !propertyUndoPushed {
            pushUndo()
            propertyUndoPushed = true
        }
        annotations[i] = a
        needsDisplay = true
    }

    /// 주석을 고르고, 툴바의 색·크기·서체를 그 주석에 맞춘다
    private func select(_ index: Int?) {
        selectedIndex = nil
        guard let index, annotations.indices.contains(index) else { needsDisplay = true; return }
        let a = annotations[index]
        // 고르기 전에 맞춰야 맞추는 동안 주석이 바뀐 걸로 치지 않는다
        sizes[a.sizeKind] = a.size
        color = a.color
        if case .text = a.shape { fontName = a.fontName }
        selectedIndex = index
        needsDisplay = true
    }

    /// 바뀌기 전 상태를 실행 취소 기록에 남긴다
    private func pushUndo(_ snapshot: [Annotation]? = nil) {
        undoStack.append(snapshot ?? annotations)
        redoStack.removeAll()
    }

    private func deleteSelected() {
        guard let i = selectedIndex, annotations.indices.contains(i) else { return }
        pushUndo()
        annotations.remove(at: i)
        selectedIndex = nil
        needsDisplay = true
    }

    /// 고른 상자 도형의 손잡이 가운데 p 근처의 것
    private func annotationHandle(at p: CGPoint) -> (index: Int, handle: Geometry.Handle, rect: CGRect)? {
        guard phase == .editing, textField == nil, let i = selectedIndex, annotations.indices.contains(i),
              let r = annotations[i].boxRect else { return nil }
        guard let h = Geometry.Handle.allCases.first(where: {
            let q = Geometry.handlePoint($0, of: r)
            return abs(q.x - p.x) <= 6 && abs(q.y - p.y) <= 6
        }) else { return nil }
        return (i, h, r)
    }

    /// p 근처의 선택 영역 손잡이
    private func handle(at p: CGPoint) -> Geometry.Handle? {
        guard phase == .editing, textField == nil, let sel = selection else { return nil }
        return Geometry.Handle.allCases.first {
            let q = Geometry.handlePoint($0, of: sel)
            return abs(q.x - p.x) <= 7 && abs(q.y - p.y) <= 7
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

    private func resizeCursor(for h: Geometry.Handle) -> NSCursor {
        if #available(macOS 15.0, *) {
            let position: NSCursor.FrameResizePosition = switch h {
            case .topLeft: .topLeft
            case .top: .top
            case .topRight: .topRight
            case .right: .right
            case .bottomRight: .bottomRight
            case .bottom: .bottom
            case .bottomLeft: .bottomLeft
            case .left: .left
            }
            return .frameResize(position: position, directions: .all)
        }
        switch h {
        case .left, .right: return .resizeLeftRight
        case .top, .bottom: return .resizeUpDown
        default: return .crosshair
        }
    }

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
        if phase == .editing, toolbarHit(p) != nil || toolbarLayout()?.strip?.contains(p) == true {
            NSCursor.arrow.set()
        } else if let a = annotationHandle(at: p) {
            resizeCursor(for: a.handle).set()
        } else if let h = handle(at: p) {
            resizeCursor(for: h).set()
        } else if phase == .editing, tool == nil, annotationIndex(at: p, in: annotations) != nil {
            NSCursor.pointingHand.set()
        } else if phase == .editing, let tool, boxAnnotationIndex(at: p, in: annotations, tool: tool) != nil {
            NSCursor.openHand.set()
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

        // 서체 목록이 열려 있으면 고르거나 닫기만 한다
        if fontListOpen {
            if let list = fontListLayout(), list.frame.contains(p) {
                if let row = list.rows.first(where: { $0.1.contains(p) }) {
                    if let choice = row.0 { fontName = choice.name } else { openFontPanel() }
                }
            }
            fontListOpen = false
            refocusText()
            needsDisplay = true
            return
        }

        // 툴바·슬라이더 줄을 누를 때는 쓰던 글자를 닫지 않는다 (색·크기·서체를 바로 반영하려고)
        let onToolbar = phase == .editing && (toolbarLayout()?.block.contains(p) ?? false)
        if !onToolbar { commitText() }

        if phase == .editing, let item = toolbarHit(p) {
            perform(item)
            refocusText()
            return
        }
        // 크기 슬라이더 줄: 손잡이·트랙을 누르면 바로 그 값으로, 끌면 따라간다. 줄의 나머지는 클릭을 먹는다
        if phase == .editing, let layout = toolbarLayout(), let strip = layout.strip, strip.contains(p) {
            if let button = layout.fontButton, button.contains(p) {
                fontListOpen.toggle()
                needsDisplay = true
                return
            }
            if let track = layout.track, track.insetBy(dx: -8, dy: -10).contains(p) {
                drag = .slider
                setSlider(x: p.x, track: track)
            }
            refocusText()
            return
        }

        switch phase {
        case .choosing, .selecting:
            session?.claim(self)
            drag = .pending(start: p)

        case .editing:
            guard let sel = selection else { return }
            // 고른 상자 도형의 손잡이: 도형 크기 바꾸기 (영역 손잡이보다 먼저)
            if let (i, h, r) = annotationHandle(at: p) {
                drag = .resizeAnnotation(index: i, handle: h, original: r, before: annotations)
                needsDisplay = true
                return
            }
            // 선택 영역 테두리 손잡이: 영역 크기 바꾸기
            if let h = handle(at: p) {
                drag = .resize(handle: h, original: sel)
                needsDisplay = true
                return
            }
            // 이미 적은 텍스트: 텍스트 도구로 클릭하거나, 도구 없이 더블클릭하면 다시 고친다
            if let i = textAnnotationIndex(at: p), tool == .text || (tool == nil && event.clickCount == 2) {
                drag = .none
                beginText(editing: i)
                needsDisplay = true
                return
            }
            if event.clickCount == 2, tool == nil, sel.contains(p) {
                finish(.copy)
                return
            }
            // 도구 없이 이미 그린 주석을 누르거나, 상자 도구를 켠 채 같은 도구로 그린 상자 안을 누르면 고르고, 끌면 옮긴다
            let hit = tool.map { boxAnnotationIndex(at: p, in: annotations, tool: $0) } ?? annotationIndex(at: p, in: annotations)
            if let i = hit {
                select(i)
                drag = .moveAnnotation(index: i, start: p, original: annotations[i], before: annotations)
                NSCursor.closedHand.set()
                needsDisplay = true
                return
            }
            select(nil)
            if let tool {
                guard sel.contains(p) else { return }
                if tool == .text {
                    beginText(at: p)
                } else if tool == .pen {
                    drag = .annotate(start: p)
                    draft = Annotation(shape: .pen([p]), color: color, lineWidth: lineWidth)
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
        case .annotate(_) where tool == .pen:
            // 펜: 지나간 점을 모은다 (너무 촘촘한 점은 건너뛴다)
            guard let sel = selection, var d = draft, case .pen(var points) = d.shape else { return }
            let q = Geometry.clamp(p, to: sel)
            if let last = points.last, hypot(q.x - last.x, q.y - last.y) < 1.5 { return }
            points.append(q)
            d.shape = .pen(points)
            draft = d
        case .annotate(let start):
            guard let tool, let sel = selection else { return }
            var end = Geometry.clamp(p, to: sel)
            if shift { end = Geometry.clamp(Geometry.constrained(from: start, to: end, tool: tool), to: sel) }
            draft = Annotation.make(tool: tool, from: start, to: end, color: color, lineWidth: lineWidth, mosaicBlock: mosaicBlock)
        case .slider:
            if let track = toolbarLayout()?.track { setSlider(x: point(event).x, track: track) }
        case .moveAnnotation(let i, let start, let original, _):
            guard annotations.indices.contains(i) else { return }
            annotations[i] = original.offsetBy(dx: p.x - start.x, dy: p.y - start.y)
        case .resize(let h, let original):
            selection = Geometry.resize(original, handle: h, to: p).intersection(bounds)
        case .resizeAnnotation(let i, let h, let original, _):
            guard annotations.indices.contains(i), let sel = selection else { return }
            annotations[i].boxRect = Geometry.resize(original, handle: h, to: Geometry.clamp(p, to: sel), minSize: 4)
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
            if session?.mode == .record {
                // 창이면 화면 밖으로 나간 부분까지 포함한 창 테두리, 아니면 화면 전체
                session?.chooseRecordTarget(rect: hoverWindow?.frame ?? bounds, windowID: hoverWindow?.id, shot: shot)
                drag = .none
                return
            }
            if let window = hoverWindow { isolate(window) }
            hoverRect = nil
            hoverWindow = nil
            phase = .editing
        case .area:
            if let sel = selection, sel.width >= 4, sel.height >= 4 {
                if session?.mode == .record {
                    session?.chooseRecordTarget(rect: sel.integral, windowID: nil, shot: shot)
                    drag = .none
                    return
                }
                phase = .editing
            } else {
                selection = nil
                phase = .choosing
                updateHover(at: point(event))
            }
        case .annotate:
            if let d = draft, d.isMeaningful {
                pushUndo()
                annotations.append(d)
                // 상자 도형은 바로 골라 두어 손잡이로 크기를 바꾸고 안을 끌어 옮길 수 있게 한다
                if d.boxRect != nil {
                    select(annotations.count - 1)
                    justDrawn = true
                }
            }
        case .moveAnnotation(let i, _, let original, let before):
            // 실제로 옮겼을 때만 실행 취소 기록
            if annotations.indices.contains(i), annotations[i] != original { pushUndo(before) }
        case .resizeAnnotation(let i, _, let original, let before):
            if annotations.indices.contains(i), annotations[i].boxRect != original { pushUndo(before) }
        case .move, .resize:
            break
        case .slider:
            refocusText()
        }
        drag = .none
        draft = nil
        updateCursor(at: point(event))
        needsDisplay = true
    }

    /// 오른쪽 클릭: 자주 쓰는 색 칸 위면 그 칸 바꾸기, 아니면 캡처 취소
    override func rightMouseDown(with event: NSEvent) {
        if phase == .editing, case .color(let i)? = toolbarHit(point(event)) {
            openColorPanel(slot: i)
            needsDisplay = true
            return
        }
        session?.cancel()
    }

    /// 스크롤로 지금 도구의 굵기·글자 크기·모자이크 세기를 바꾼다
    override func scrollWheel(with event: NSEvent) {
        guard phase == .editing else { return }
        scrollAccumulator += event.scrollingDeltaY
        let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 24 : 1
        if abs(scrollAccumulator) >= threshold {
            currentSize += scrollAccumulator > 0 ? currentStep : -currentStep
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
            if fontListOpen {
                fontListOpen = false
                needsDisplay = true
            } else if selectedIndex != nil, !justDrawn {
                select(nil)
            } else {
                session?.cancel()
            }
            return
        case 36, 76: // Return, Enter
            if phase == .editing { finish(.copy) }
            return
        case 51, 117: // Delete, Forward Delete
            deleteSelected()
            return
        default:
            break
        }
        guard phase == .editing, let key = KeyMap.key(event) else { return }
        if let t = Tool.forShortcut(key) {
            select(nil)
            tool = (tool == t) ? nil : t
        } else if key == "s" {
            startScroll()
            return
        } else if key == "v" {
            // 고르기 모드: 도구를 끄고 이미 그린 주석을 누르면 고른다
            tool = nil
        } else if key == "[" {
            currentSize -= currentStep
        } else if key == "]" {
            currentSize += currentStep
        } else if key == "c" {
            openColorPanel()
        } else if let n = Int(key), (1...palette.count).contains(n) {
            editingPaletteSlot = nil
            color = palette[n - 1]
        }
        needsDisplay = true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard textField == nil, phase == .editing, event.modifierFlags.contains(.command),
              let key = KeyMap.key(event)
        else { return super.performKeyEquivalent(with: event) }
        switch key {
        case "z":
            event.modifierFlags.contains(.shift) ? redo() : undo()
        case "c":
            finish(.copy)
        case "s":
            finish(.save)
        case "p":
            pin()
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
        case .tool(let t):
            commitText()
            fontListOpen = false
            select(nil)
            tool = (tool == t) ? nil : t
        case .color(let i):
            editingPaletteSlot = nil
            color = palette[i]
        case .picker: openColorPanel()
        case .undo:
            commitText()
            undo()
        case .save: finish(.save)
        case .pin: pin()
        case .scroll: startScroll()
        case .copy: finish(.copy)
        case .close: session?.cancel()
        }
        needsDisplay = true
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(annotations)
        annotations = previous
        selectedIndex = nil
        needsDisplay = true
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(annotations)
        annotations = next
        selectedIndex = nil
        needsDisplay = true
    }

    /// 스크롤 캡처로 넘어간다 (그려 둔 도형은 쓰지 않는다)
    private func startScroll() {
        guard let sel = selection, sel.width >= 20, sel.height >= 40 else { return }
        commitText()
        session?.startScrollCapture(rect: sel, shot: shot)
    }

    /// 찍은 자리에 그대로 떠 있는 창으로 고정한다
    private func pin() {
        guard let sel = selection, let window else { return }
        finish(.pin(window.convertToScreen(convert(sel, to: nil))))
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

    /// 새 텍스트(existing이 nil) 또는 이미 있는 텍스트를 입력 칸으로 연다
    private func beginText(at p: CGPoint, existing: Annotation? = nil) {
        textOrigin = p
        textFontSize = existing?.fontSize ?? fontSize
        textColor = existing?.color ?? color
        textFontName = existing == nil ? fontName : existing?.fontName

        var string = ""
        if let existing, case .text(let s, _) = existing.shape { string = s }
        let field = NSTextField(string: string)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = Renderer.font(size: textFontSize, name: textFontName) as NSFont
        field.textColor = NSColor(cgColor: textColor.cgColor)
        field.delegate = self
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        // NSTextField는 글자를 왼쪽으로 2pt 들여 그린다. 저장 이미지와 위치를 맞추려고 그만큼 당긴다
        field.frame = CGRect(x: p.x - 2, y: p.y, width: 60,
                             height: Renderer.lineHeight(fontSize: textFontSize, fontName: textFontName) + 2)
        addSubview(field)
        textField = field
        resizeTextField()
        window?.makeFirstResponder(field)
        moveCaretToEnd()
    }

    /// 이미 적은 텍스트를 다시 고친다. 도구·색·크기·서체를 그 글자에 맞춰서, 툴바로 바로 바꿀 수 있게 한다
    private func beginText(editing index: Int) {
        let a = annotations[index]
        guard case .text(_, let origin) = a.shape else { return }
        select(nil)
        annotations.remove(at: index)
        editingTextIndex = index
        editingTextOriginal = a
        tool = .text
        color = a.color
        sizes[.text] = a.fontSize
        fontName = a.fontName
        beginText(at: origin, existing: a)
    }

    /// 화면 위에서 p에 있는 텍스트 주석 (겹치면 위에 그려진 것)
    private func textAnnotationIndex(at p: CGPoint) -> Int? {
        annotations.indices.reversed().first { annotations[$0].textBounds?.insetBy(dx: -4, dy: -4).contains(p) == true }
    }

    private func commitText() {
        guard let field = textField else { return }
        textField = nil
        let text = field.stringValue
        field.delegate = nil
        field.removeFromSuperview()
        let a = Annotation(shape: .text(text, origin: textOrigin), color: textColor, lineWidth: lineWidth,
                           fontSize: textFontSize, fontName: textFontName)
        // 실행 취소로 돌아갈 상태: 고치던 글자면 원래 글자가 제자리에 있는 목록
        var before = annotations
        if let original = editingTextOriginal, let i = editingTextIndex { before.insert(original, at: min(i, before.count)) }
        if a.isMeaningful {
            // 고치던 글자는 원래 자리(그리는 순서)에 되돌려 놓는다
            if let i = editingTextIndex { annotations.insert(a, at: min(i, annotations.count)) } else { annotations.append(a) }
            if a != editingTextOriginal { pushUndo(before) }
        } else if editingTextOriginal != nil {
            // 고치던 글자를 다 지우면 그 글자를 지운 것
            pushUndo(before)
        }
        editingTextIndex = nil
        editingTextOriginal = nil
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    private func cancelText() {
        textField?.delegate = nil
        textField?.removeFromSuperview()
        textField = nil
        // 고치던 글자였으면 원래대로 되돌린다
        if let original = editingTextOriginal, let i = editingTextIndex {
            annotations.insert(original, at: min(i, annotations.count))
        }
        editingTextIndex = nil
        editingTextOriginal = nil
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    /// 입력 중에 색·크기·서체를 바꾸면 입력 칸에 바로 반영한다
    private func syncTextField() {
        guard let field = textField else { return }
        textColor = color
        textFontSize = fontSize
        textFontName = fontName
        field.font = Renderer.font(size: textFontSize, name: textFontName) as NSFont
        field.textColor = NSColor(cgColor: textColor.cgColor)
        field.frame.size.height = Renderer.lineHeight(fontSize: textFontSize, fontName: textFontName) + 2
        resizeTextField()
        needsDisplay = true
    }

    /// 툴바를 눌러 입력 칸에서 포커스가 빠졌으면 돌려준다 (안 그러면 글자가 단축키로 먹힌다)
    private func refocusText() {
        guard let field = textField, window?.firstResponder !== field.currentEditor() else { return }
        window?.makeFirstResponder(field)
        moveCaretToEnd()
    }

    private func moveCaretToEnd() {
        guard let field = textField else { return }
        field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.utf16.count, length: 0)
    }

    private func resizeTextField() {
        guard let field = textField, let sel = selection else { return }
        let width = (Renderer.textBounds(field.stringValue, origin: .zero, fontSize: textFontSize, fontName: textFontName).width + 14).rounded(.up)
        field.frame.size.width = min(max(60, width), max(60, sel.maxX - field.frame.minX))
    }

    func controlTextDidChange(_ obj: Notification) {
        resizeTextField()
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
        .line: "line.diagonal", .pen: "pencil.tip", .mosaic: "checkerboard.rectangle", .text: "textformat",
    ]

    private static var toolNames: [Tool: String] { [
        .rectangle: L("사각형", "Rectangle"), .ellipse: L("원", "Ellipse"), .arrow: L("화살표", "Arrow"), .line: L("선", "Line"), .pen: L("펜", "Pen"), .mosaic: L("모자이크", "Mosaic"), .text: L("텍스트", "Text"),
    ] }

    private let button: CGFloat = 30
    private let gap: CGFloat = 2
    private let pad: CGFloat = 6
    private let separator: CGFloat = 11

    private struct ToolbarLayout {
        /// 버튼 줄
        var frame: CGRect
        var items: [(Item, CGRect)]
        /// 도구를 골랐을 때 버튼 줄에 붙는 크기 슬라이더 줄
        var strip: CGRect?
        var track: CGRect?
        /// 버튼 줄과 슬라이더 줄을 합친 덩어리 (색상 패널을 여기에 붙인다)
        var block: CGRect
        /// 텍스트 도구일 때 슬라이더 줄 오른쪽의 서체 버튼
        var fontButton: CGRect?
        /// 덩어리가 선택 영역 아래에 있으면 true, 위면 false
        var below: Bool
    }

    private let stripHeight: CGFloat = 34
    private let stripWidth: CGFloat = 320
    private let fontButtonWidth: CGFloat = 150

    // MARK: - 서체 목록 (툴바에 붙어서 뜬다)

    private struct FontListLayout {
        var frame: CGRect
        /// nil이면 "모든 서체…" 줄
        var rows: [(FontChoice?, CGRect)]
    }

    private func fontListLayout() -> FontListLayout? {
        guard fontListOpen, let layout = toolbarLayout(), let button = layout.fontButton else { return nil }
        let choices = FontChoice.available(including: fontName)
        let rowHeight: CGFloat = 30, width: CGFloat = 240
        let height = CGFloat(choices.count + 1) * rowHeight + 10
        var x = button.maxX - width
        x = min(max(x, 6), bounds.width - width - 6)
        var y = layout.below ? layout.block.maxY + 6 : layout.block.minY - 6 - height
        if y + height > bounds.maxY - 4 { y = layout.block.minY - 6 - height }
        if y < 4 { y = min(layout.block.maxY + 6, bounds.maxY - height - 4) }
        let frame = CGRect(x: x, y: y, width: width, height: height)
        var rows: [(FontChoice?, CGRect)] = []
        for (i, c) in (choices.map { Optional($0) } + [nil]).enumerated() {
            rows.append((c, CGRect(x: frame.minX + 5, y: frame.minY + 5 + CGFloat(i) * rowHeight, width: width - 10, height: rowHeight)))
        }
        return FontListLayout(frame: frame, rows: rows)
    }

    private func drawFontList() {
        guard let list = fontListLayout() else { return }
        let mouse = window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) }
        drawPanelBackground(list.frame)
        for (choice, rect) in list.rows {
            if let mouse, rect.contains(mouse) {
                NSColor.black.withAlphaComponent(0.07).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
            }
            let font: NSFont = choice?.font(size: 15) ?? NSFont.systemFont(ofSize: 13)
            let title = (choice?.title ?? L("모든 서체…", "All Fonts…")) as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: choice == nil ? NSColor(white: 0.4, alpha: 1) : NSColor(white: 0.15, alpha: 1),
            ]
            let size = title.size(withAttributes: attrs)
            title.draw(at: CGPoint(x: rect.minX + 28, y: rect.midY - size.height / 2), withAttributes: attrs)
            if let choice, choice.name == fontName {
                drawSymbol("checkmark", in: CGRect(x: rect.minX + 2, y: rect.minY, width: 24, height: rect.height), tint: .controlAccentColor)
            }
        }
    }

    /// macOS 서체 패널 (목록에 없는 서체). 툴바 옆에 붙여 오버레이보다 위에 띄운다
    private func openFontPanel() {
        let manager = NSFontManager.shared
        manager.target = self
        manager.setSelectedFont(Renderer.font(size: fontSize, name: fontName) as NSFont, isMultiple: false)
        let panel = NSFontPanel.shared
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        positionColorPanel(panel)
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    /// 서체 패널에서 고른 서체 (크기는 툴바 슬라이더를 따른다)
    @objc func changeFont(_ sender: NSFontManager?) {
        guard let manager = sender else { return }
        let current = Renderer.font(size: fontSize, name: fontName) as NSFont
        fontName = manager.convert(current).fontName
        needsDisplay = true
    }
    private let stripGap: CGFloat = 4

    /// 도구막대 안의 항목과 위치. 선택 영역 아래 오른쪽에 붙이고, 자리가 없으면 위, 그것도 없으면 안쪽.
    /// 도구를 고르면 크기 슬라이더 줄이 선택 영역에서 먼 쪽에 붙는다
    private func toolbarLayout() -> ToolbarLayout? {
        guard phase == .editing, let sel = selection else { return nil }
        let groups: [[Item]] = [
            Tool.allCases.map { .tool($0) },
            palette.indices.map { .color($0) } + [.picker],
            [.undo, .close, .scroll, .pin, .save, .copy],
        ]
        var width = pad * 2
        for (i, g) in groups.enumerated() {
            width += CGFloat(g.count) * button + CGFloat(g.count - 1) * gap
            if i < groups.count - 1 { width += separator }
        }
        let height = button + pad * 2
        let hasStrip = tool != nil
        let blockHeight = height + (hasStrip ? stripGap + stripHeight : 0)

        var x = sel.maxX - width
        x = min(max(x, 6), bounds.width - width - 6)
        var y = sel.maxY + 8
        var below = true
        if y + blockHeight > bounds.maxY - 6 { y = sel.minY - 8 - blockHeight; below = false }
        if y < 6 { y = sel.maxY - blockHeight - 8; below = true }

        let mainY = below ? y : y + (hasStrip ? stripHeight + stripGap : 0)
        let frame = CGRect(x: x, y: mainY, width: width, height: height)

        var items: [(Item, CGRect)] = []
        var cx = frame.minX + pad
        for (i, g) in groups.enumerated() {
            for (j, item) in g.enumerated() {
                items.append((item, CGRect(x: cx, y: frame.minY + pad, width: button, height: button)))
                cx += button + (j < g.count - 1 ? gap : 0)
            }
            if i < groups.count - 1 { cx += separator }
        }

        var strip: CGRect?
        var track: CGRect?
        var fontButton: CGRect?
        if hasStrip {
            let isText = tool == .text
            let w = isText ? stripWidth + fontButtonWidth + 8 : stripWidth
            let sy = below ? frame.maxY + stripGap : y
            let sx = min(max(frame.maxX - w, 6), bounds.width - w - 6)
            let r = CGRect(x: sx, y: sy, width: w, height: stripHeight)
            strip = r
            let right = isText ? fontButtonWidth + 8 : 0
            track = CGRect(x: r.minX + 108, y: r.midY - 2, width: r.width - 108 - 52 - right, height: 4)
            if isText {
                fontButton = CGRect(x: r.maxX - 6 - fontButtonWidth, y: r.minY + 4, width: fontButtonWidth, height: r.height - 8)
            }
        }
        let block = strip.map { frame.union($0) } ?? frame
        return ToolbarLayout(frame: frame, items: items, strip: strip, track: track, block: block, fontButton: fontButton, below: below)
    }

    private func setSlider(x: CGFloat, track: CGRect) {
        let range = Sizes.range(for: Sizes.kind(for: tool))
        currentSize = range.value(atFraction: (x - track.minX) / track.width)
    }

    private func toolbarHit(_ p: CGPoint) -> Item? {
        guard let layout = toolbarLayout(), layout.frame.contains(p) else { return nil }
        return layout.items.first { $0.1.contains(p) }?.0
    }

    private func drawToolbar() {
        guard let layout = toolbarLayout() else { return }
        let mouse = window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) }

        drawPanelBackground(layout.frame)
        if let strip = layout.strip, let track = layout.track { drawSizeStrip(strip, track: track, fontButton: layout.fontButton) }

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
                NSColor(cgColor: palette[i].cgColor)?.setFill()
                let path = NSBezierPath(ovalIn: dot)
                path.fill()
                NSColor.black.withAlphaComponent(0.2).setStroke()
                path.lineWidth = 1
                path.stroke()
                if editingPaletteSlot == i {
                    // 색상 패널로 바꾸는 중인 칸: 강조색 점선 고리
                    let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 3, dy: 3))
                    ring.lineWidth = 2
                    ring.setLineDash([3, 2], count: 2, phase: 0)
                    NSColor.controlAccentColor.setStroke()
                    ring.stroke()
                } else if palette[i] == color {
                    let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 4, dy: 4))
                    ring.lineWidth = 2
                    NSColor(white: 0.25, alpha: 1).setStroke()
                    ring.stroke()
                }
            case .picker:
                drawPickerButton(in: rect)
            case .undo:
                let enabled = !undoStack.isEmpty
                drawSymbol("arrow.uturn.backward", in: rect, tint: NSColor(white: enabled ? 0.2 : 0.7, alpha: 1))
            case .close:
                drawSymbol("xmark", in: rect, tint: NSColor(white: 0.2, alpha: 1))
            case .save:
                drawSymbol("square.and.arrow.down", in: rect, tint: NSColor(white: 0.2, alpha: 1))
            case .pin:
                drawSymbol("pin", in: rect, tint: NSColor(white: 0.2, alpha: 1))
            case .scroll:
                drawSymbol("arrow.down.document", in: rect, tint: NSColor(white: 0.2, alpha: 1))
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
        case .color(let i):
            return editingPaletteSlot == i ? L("색상 패널에서 고르면 이 칸이 바뀝니다", "Pick in the color panel to change this swatch") : L("색  \(i + 1)  ·  오른쪽 클릭으로 바꾸기", "Color  \(i + 1)  ·  right-click to change")
        case .picker: return L("색 고르기 (색상환·스포이드)  C", "Pick a color (wheel, eyedropper)  C")
        case .undo: return L("실행 취소  ⌘Z", "Undo  ⌘Z")
        case .close: return L("취소  Esc", "Cancel  Esc")
        case .save: return L("파일로 저장  ⌘S", "Save to file  ⌘S")
        case .pin: return L("화면에 고정 (떠 있는 창)  ⌘P", "Pin to screen (floating)  ⌘P")
        case .scroll: return L("스크롤 캡처 (긴 화면 이어 찍기)  S", "Scrolling capture (stitch a long page)  S")
        case .copy: return L("클립보드에 복사  ↩", "Copy to clipboard  ↩")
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
        let custom = !palette.contains(color)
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
    /// slot을 주면 그 자주 쓰는 색 칸을 바꾸고, 없으면 지금 색만 바꾼다
    private func openColorPanel(slot: Int? = nil) {
        editingPaletteSlot = slot
        if let slot { color = palette[slot] }
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.color = NSColor(cgColor: color.cgColor) ?? .systemRed
        panel.setTarget(self)
        panel.setAction(#selector(colorPanelChanged(_:)))
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        positionColorPanel(panel)
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    /// 색상 패널을 툴바 덩어리에 붙인다: 툴바가 선택 영역 아래면 그 아래, 위면 그 위.
    /// 자리가 없으면 툴바 오른쪽, 그래도 없으면 왼쪽. 가로는 색 고르기 버튼에 맞춘다
    private func positionColorPanel(_ panel: NSPanel) {
        guard let layout = toolbarLayout(), let win = window, let screen = win.screen else { return }
        let block = win.convertToScreen(convert(layout.block, to: nil))
        let picker = layout.items.first { $0.0 == .picker }.map { win.convertToScreen(convert($0.1, to: nil)) } ?? block
        let size = panel.frame.size
        let visible = screen.visibleFrame
        let gap: CGFloat = 6

        // 화면 좌표는 y가 위로 커진다: 툴바가 선택 영역 "아래"면 패널은 block.minY 아래쪽
        let belowY = block.minY - gap - size.height
        let aboveY = block.maxY + gap
        var origin = CGPoint(x: picker.minX - 10, y: layout.below ? belowY : aboveY)
        let fitsVertically = origin.y >= visible.minY && origin.y + size.height <= visible.maxY
        if !fitsVertically {
            // 옆에 붙이기 (위쪽 끝을 툴바에 맞춤)
            origin.y = block.maxY - size.height
            origin.x = block.maxX + gap
            if origin.x + size.width > visible.maxX { origin.x = block.minX - gap - size.width }
        }
        origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
        origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)
        panel.setFrameOrigin(origin)
    }

    @objc private func colorPanelChanged(_ sender: NSColorPanel) {
        guard let rgba = RGBA(sender.color) else { return }
        if let slot = editingPaletteSlot, palette.indices.contains(slot) {
            palette[slot] = rgba
            PaletteMemory.colors = palette
        }
        color = rgba
        needsDisplay = true
    }

    private func drawPanelBackground(_ rect: CGRect) {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 10
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        NSColor(white: 0.98, alpha: 1).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// 크기 슬라이더 줄: [이름] ──●── [값]
    private func drawSizeStrip(_ strip: CGRect, track: CGRect, fontButton: CGRect?) {
        drawPanelBackground(strip)
        let kind = Sizes.kind(for: tool)
        let range = Sizes.range(for: kind)
        let value = currentSize
        let name: String
        switch kind {
        case .stroke: name = L("굵기", "Width")
        case .text: name = L("글자 크기", "Text size")
        case .mosaic: name = L("모자이크 세기", "Mosaic strength")
        }

        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor(white: 0.2, alpha: 1),
        ]
        let label = name as NSString
        let labelSize = label.size(withAttributes: labelAttrs)
        label.draw(at: CGPoint(x: strip.minX + 12, y: strip.midY - labelSize.height / 2), withAttributes: labelAttrs)

        // 트랙: 채워진 부분은 지금 색 (모자이크는 강조색)
        let fill = kind == .mosaic ? NSColor.controlAccentColor : (NSColor(cgColor: color.cgColor) ?? .controlAccentColor)
        NSColor(white: 0.85, alpha: 1).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        let knobX = track.minX + range.fraction(of: value) * track.width
        fill.setFill()
        NSBezierPath(roundedRect: CGRect(x: track.minX, y: track.minY, width: knobX - track.minX, height: track.height), xRadius: 2, yRadius: 2).fill()

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.set()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: CGRect(x: knobX - 8, y: track.midY - 8, width: 16, height: 16)).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.withAlphaComponent(0.15).setStroke()
        NSBezierPath(ovalIn: CGRect(x: knobX - 8, y: track.midY - 8, width: 16, height: 16)).stroke()

        let valueAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor(white: 0.35, alpha: 1),
        ]
        let text = "\(Int(value))" as NSString
        let size = text.size(withAttributes: valueAttrs)
        let valueRight = (fontButton?.minX ?? strip.maxX) - (fontButton == nil ? 14 : 10)
        text.draw(at: CGPoint(x: valueRight - size.width, y: strip.midY - size.height / 2), withAttributes: valueAttrs)

        // 서체 버튼: 지금 서체 이름을 그 서체로 보여 준다
        if let button = fontButton {
            NSColor.black.withAlphaComponent(fontListOpen ? 0.1 : 0.05).setFill()
            NSBezierPath(roundedRect: button, xRadius: 6, yRadius: 6).fill()
            let title = FontChoice.title(for: fontName) as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: FontChoice(name: fontName, title: "").font(size: 13),
                .foregroundColor: NSColor(white: 0.15, alpha: 1),
            ]
            let ts = title.size(withAttributes: attrs)
            let maxWidth = button.width - 30
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: CGRect(x: button.minX + 8, y: button.minY, width: maxWidth, height: button.height)).addClip()
            title.draw(at: CGPoint(x: button.minX + 8, y: button.midY - ts.height / 2), withAttributes: attrs)
            NSGraphicsContext.restoreGraphicsState()
            drawSymbol("chevron.down", in: CGRect(x: button.maxX - 22, y: button.minY, width: 18, height: button.height),
                       tint: NSColor(white: 0.35, alpha: 1))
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
            if let a = selectedAnnotation {
                let outline = NSBezierPath(roundedRect: a.bounds.insetBy(dx: -max(5, a.lineWidth), dy: -max(5, a.lineWidth)), xRadius: 4, yRadius: 4)
                outline.lineWidth = 1.5
                outline.setLineDash([5, 3], count: 2, phase: 0)
                NSColor.white.setStroke()
                outline.stroke()
                outline.setLineDash([5, 3], count: 2, phase: 5)
                NSColor.controlAccentColor.setStroke()
                outline.stroke()
                // 상자 도형은 손잡이 8개 (끌어서 크기 바꾸기)
                if let r = a.boxRect, textField == nil {
                    for h in Geometry.Handle.allCases {
                        let q = Geometry.handlePoint(h, of: r)
                        let dot = NSBezierPath(rect: CGRect(x: q.x - 3.5, y: q.y - 3.5, width: 7, height: 7))
                        NSColor.white.setFill()
                        dot.fill()
                        dot.lineWidth = 1.5
                        NSColor.controlAccentColor.setStroke()
                        dot.stroke()
                    }
                }
            }
            ctx.restoreGState()
        }

        let border = NSBezierPath(rect: focus.insetBy(dx: -1, dy: -1))
        border.lineWidth = 2
        NSColor.controlAccentColor.setStroke()
        border.stroke()

        if phase == .editing, textField == nil {
            // 테두리 손잡이 (끌어서 영역 크기 바꾸기)
            for h in Geometry.Handle.allCases {
                let q = Geometry.handlePoint(h, of: focus)
                let dot = NSBezierPath(ovalIn: CGRect(x: q.x - 4, y: q.y - 4, width: 8, height: 8))
                NSColor.white.setFill()
                dot.fill()
                dot.lineWidth = 1.5
                NSColor.controlAccentColor.setStroke()
                dot.stroke()
            }
        }
        drawSizeLabel(for: focus)
        drawToolbar()
        if session?.mode == .record, phase != .editing { drawRecordHint() }
        drawFontList()
    }

    /// 녹화 모드 안내 (화면 위쪽 가운데)
    private func drawRecordHint() {
        let text = L("● 녹화할 창을 클릭하거나 영역을 드래그하세요  ·  빈 곳 클릭은 화면 전체  ·  Esc 취소", "● Click a window or drag an area to record  ·  click empty space for the whole screen  ·  Esc to cancel") as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let size = text.size(withAttributes: attrs)
        let box = CGRect(x: bounds.midX - size.width / 2 - 14, y: 40, width: size.width + 28, height: size.height + 14)
        NSColor.systemRed.withAlphaComponent(0.92).setFill()
        NSBezierPath(roundedRect: box, xRadius: box.height / 2, yRadius: box.height / 2).fill()
        text.draw(at: CGPoint(x: box.minX + 14, y: box.minY + 7), withAttributes: attrs)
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
