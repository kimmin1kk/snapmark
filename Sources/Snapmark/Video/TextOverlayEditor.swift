import SnapmarkCore
import SwiftUI

/// 미리보기 위에서 지금 보이는 텍스트를 눌러 고르고, 끌어서 원하는 자리에 놓는다.
/// 화면 가로·세로 가운데에 가까우면 붙고, 안내선과 트랙패드 진동으로 알린다
@available(macOS 26.0, *)
struct TextOverlayEditor: View {
    @Bindable var model: EditorModel
    @State private var origin: CGPoint?
    @State private var guideX = false
    @State private var guideY = false

    var body: some View {
        GeometryReader { geo in
            let canvas = model.project.canvasSize
            let shown = FrameCompositor.aspectFit(canvas, in: CGRect(origin: .zero, size: geo.size))
            let scale = shown.width / max(canvas.width, 1)
            ZStack(alignment: .topLeading) {
                // 가운데 안내선
                if guideX {
                    Rectangle().fill(Color.yellow).frame(width: 1.5, height: shown.height)
                        .offset(x: shown.midX - 0.75, y: shown.minY).allowsHitTesting(false)
                }
                if guideY {
                    Rectangle().fill(Color.yellow).frame(width: shown.width, height: 1.5)
                        .offset(x: shown.minX, y: shown.midY - 0.75).allowsHitTesting(false)
                }
                ForEach(model.project.texts(atOutput: model.playhead)) { text in
                    if let box = box(for: text, canvas: canvas, shown: shown, scale: scale) {
                        let selected = model.selection == .text(text.id)
                        Rectangle()
                            .fill(Color.white.opacity(0.001))
                            .overlay(Rectangle().strokeBorder(selected ? Color.white : Color.clear,
                                                              style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])))
                            .frame(width: box.width, height: box.height)
                            .offset(x: box.minX, y: box.minY)
                            .pointerStyle(.grabIdle)
                            .onTapGesture { model.selection = .text(text.id) }
                            .gesture(DragGesture(minimumDistance: 1)
                                .onChanged { v in
                                    if origin == nil {
                                        origin = text.position
                                        model.beginContinuousEdit()
                                        model.selection = .text(text.id)
                                    }
                                    var p = CGPoint(x: (origin?.x ?? 0.5) + v.translation.width / shown.width,
                                                    y: (origin?.y ?? 0.5) + v.translation.height / shown.height)
                                    // 가운데에서 8px 안이면 붙인다
                                    let nearX = abs(p.x - 0.5) * shown.width < 8, nearY = abs(p.y - 0.5) * shown.height < 8
                                    if nearX { p.x = 0.5 }
                                    if nearY { p.y = 0.5 }
                                    if (nearX && !guideX) || (nearY && !guideY) { Snap.feedback() }
                                    guideX = nearX; guideY = nearY
                                    p.x = min(max(p.x, 0), 1); p.y = min(max(p.y, 0), 1)
                                    model.editContinuously { pr in
                                        if let i = pr.texts.firstIndex(where: { $0.id == text.id }) { pr.texts[i].position = p }
                                    }
                                }
                                .onEnded { _ in origin = nil; guideX = false; guideY = false })
                            .help(L("끌어서 옮기기 (가운데에 붙음)", "Drag to move (snaps to the center)"))
                    }
                }
            }
        }
    }

    /// 텍스트가 차지하는 화면 위 상자 (Core Image는 y가 위로 커지므로 뒤집는다)
    private func box(for text: TextOverlay, canvas: CGSize, shown: CGRect, scale: CGFloat) -> CGRect? {
        guard let image = FrameCompositor.textImage(text, canvas: canvas) else { return nil }
        let e = image.extent
        return CGRect(x: shown.minX + e.minX * scale, y: shown.minY + (canvas.height - e.maxY) * scale,
                      width: e.width * scale, height: e.height * scale).insetBy(dx: -4, dy: -4)
    }
}
