import SnapmarkCore
import SwiftUI

/// 미리보기 위에서 고른 모자이크 영역을 상자로 보여 주고, 끌어서 옮기고 모서리로 크기를 바꾼다.
/// 영역은 영상 내용 기준 비율이라, 지금 재생 위치의 배치(여백·화면 비율)와 확대 상태로 화면 위치를 계산한다
@available(macOS 26.0, *)
struct BlurRegionEditor: View {
    @Bindable var model: EditorModel
    @State private var origin: CGRect?

    private enum Corner: CaseIterable { case topLeft, topRight, bottomLeft, bottomRight }

    var body: some View {
        GeometryReader { geo in
            if case .blur(let id)? = model.selection,
               let blur = model.project.blurs.first(where: { $0.id == id }),
               model.playhead >= blur.at - 0.001, model.playhead < blur.end,
               let map = mapping(in: geo.size) {
                let box = map.toView(blur.rect)
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(Color.red.opacity(0.12))
                        .overlay(Rectangle().strokeBorder(Color.red, style: StrokeStyle(lineWidth: 2, dash: [6, 3])))
                        .frame(width: box.width, height: box.height)
                        .offset(x: box.minX, y: box.minY)
                        .pointerStyle(.grabIdle)
                        .gesture(DragGesture(minimumDistance: 1)
                            .onChanged { v in
                                let start = beginIfNeeded(blur.rect)
                                let d = map.toContentDelta(v.translation)
                                var r = start.offsetBy(dx: d.width, dy: d.height)
                                r.origin.x = min(max(r.minX, 0), 1 - r.width)
                                r.origin.y = min(max(r.minY, 0), 1 - r.height)
                                set(id, r)
                            }
                            .onEnded { _ in origin = nil })
                    ForEach(Corner.allCases, id: \.self) { corner in
                        let p = point(of: corner, in: box)
                        Circle()
                            .fill(Color.white)
                            .overlay(Circle().strokeBorder(Color.red, lineWidth: 2))
                            .frame(width: 12, height: 12)
                            .offset(x: p.x - 6, y: p.y - 6)
                            .pointerStyle(.frameResize(position: position(of: corner)))
                            .gesture(DragGesture(minimumDistance: 1)
                                .onChanged { v in
                                    let start = beginIfNeeded(blur.rect)
                                    set(id, resized(start, corner: corner, by: map.toContentDelta(v.translation)))
                                }
                                .onEnded { _ in origin = nil })
                    }
                }
            }
        }
    }

    private func beginIfNeeded(_ rect: CGRect) -> CGRect {
        if let origin { return origin }
        origin = rect
        model.beginContinuousEdit()
        return rect
    }

    private func set(_ id: UUID, _ rect: CGRect) {
        model.editContinuously { p in if let i = p.blurs.firstIndex(where: { $0.id == id }) { p.blurs[i].rect = rect } }
    }

    private func resized(_ r: CGRect, corner: Corner, by d: CGSize) -> CGRect {
        var minX = r.minX, minY = r.minY, maxX = r.maxX, maxY = r.maxY
        switch corner {
        case .topLeft: minX += d.width; minY += d.height
        case .topRight: maxX += d.width; minY += d.height
        case .bottomLeft: minX += d.width; maxY += d.height
        case .bottomRight: maxX += d.width; maxY += d.height
        }
        minX = min(max(minX, 0), 1); maxX = min(max(maxX, 0), 1)
        minY = min(max(minY, 0), 1); maxY = min(max(maxY, 0), 1)
        let x0 = min(minX, maxX), x1 = max(minX, maxX), y0 = min(minY, maxY), y1 = max(minY, maxY)
        return CGRect(x: x0, y: y0, width: max(x1 - x0, 0.02), height: max(y1 - y0, 0.02))
    }

    private func point(of corner: Corner, in r: CGRect) -> CGPoint {
        switch corner {
        case .topLeft: return CGPoint(x: r.minX, y: r.minY)
        case .topRight: return CGPoint(x: r.maxX, y: r.minY)
        case .bottomLeft: return CGPoint(x: r.minX, y: r.maxY)
        case .bottomRight: return CGPoint(x: r.maxX, y: r.maxY)
        }
    }

    private func position(of corner: Corner) -> FrameResizePosition {
        switch corner {
        case .topLeft: return .topLeading
        case .topRight: return .topTrailing
        case .bottomLeft: return .bottomLeading
        case .bottomRight: return .bottomTrailing
        }
    }

    /// 영상 내용 비율 좌표 ↔ 미리보기 화면 좌표
    private struct Mapping {
        /// 화면에서 내용이 보이는 자리
        let placed: CGRect
        /// 그 자리에 보이는 내용 부분 (확대하면 작다)
        let window: CGRect

        func toView(_ r: CGRect) -> CGRect {
            let sx = placed.width / window.width, sy = placed.height / window.height
            return CGRect(x: placed.minX + (r.minX - window.minX) * sx, y: placed.minY + (r.minY - window.minY) * sy,
                          width: r.width * sx, height: r.height * sy)
        }

        func toContentDelta(_ d: CGSize) -> CGSize {
            CGSize(width: d.width / placed.width * window.width, height: d.height / placed.height * window.height)
        }
    }

    private func mapping(in viewSize: CGSize) -> Mapping? {
        let canvas = model.project.canvasSize
        guard let g = FrameCompositor.contentGeometry(outputTime: model.playhead, canvas: canvas,
                                                      project: model.project, cursors: model.cursors) else { return nil }
        // 플레이어는 캔버스를 화면 안에 비율 맞춰 가운데 둔다
        let shown = FrameCompositor.aspectFit(canvas, in: CGRect(origin: .zero, size: viewSize))
        let s = shown.width / canvas.width
        let placed = CGRect(x: shown.minX + g.rect.minX * s, y: shown.minY + g.rect.minY * s,
                            width: g.rect.width * s, height: g.rect.height * s)
        return Mapping(placed: placed, window: g.window)
    }
}
