import SnapmarkCore
import SwiftUI

/// 멀티트랙 타임라인: 눈금, 영상, 확대, 텍스트, 오디오. 확대·축소하고 가로로 스크롤한다
@available(macOS 26.0, *)
struct TimelineView: View {
    @Bindable var model: EditorModel

    // 끌기 상태
    @State private var dragOrigin: Double?
    /// 클립 양끝을 끌기 시작할 때의 클립 (끄는 동안 이 상태를 기준으로 다시 계산한다)
    @State private var clipOrigin: Clip?
    @State private var handleDragging = false
    @State private var hovered: UUID?
    @State private var movingClip: UUID?
    @State private var moveOffset: CGFloat = 0
    @State private var targetedLane: Lane?
    /// 붙이기: 지금 붙은 시간 (노란 안내선), 클립 순서 바꾸기에서 들어갈 자리 (파란 선)
    @State private var snapGuide: Double?
    @State private var insertMarker: Double?
    /// 마우스를 올린 시간 (회색 선)
    @State private var hoverTime: Double?
    @State private var pinchBase: Double?
    @AppStorage("editor.snapping") private var snapping = true

    // 스크롤 따라가기
    @State private var scroll = ScrollPosition(edge: .leading)
    @State private var visibleX: CGFloat = 0
    @State private var visibleWidth: CGFloat = 800

    enum Lane { case video, text, audio }

    private let labelWidth: CGFloat = 64
    private let rulerHeight: CGFloat = 22
    private let videoHeight: CGFloat = 58
    private let zoomHeight: CGFloat = 22
    private let textHeight: CGFloat = 28
    private let blurHeight: CGFloat = 24
    private let audioHeight: CGFloat = 34
    private let gap: CGFloat = 6
    private let lead: CGFloat = 10

    private var pps: CGFloat { CGFloat(model.pixelsPerSecond) }
    private func x(_ t: Double) -> CGFloat { lead + CGFloat(t) * pps }
    private func t(_ x: CGFloat) -> Double { max(0, Double((x - lead) / pps)) }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            HStack(spacing: 0) {
                labels
                Divider()
                GeometryReader { geo in
                    ScrollView(.horizontal) {
                        lanes(minWidth: geo.size.width)
                    }
                    .scrollPosition($scroll)
                    .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, v in visibleX = v }
                    .onAppear { visibleWidth = geo.size.width; fit(width: geo.size.width) }
                    .onChange(of: geo.size.width) { _, w in visibleWidth = w }
                    // 확대·축소할 때 마우스(없으면 재생 위치)가 화면에서 같은 자리에 남게 스크롤을 맞춘다
                    .onChange(of: model.pixelsPerSecond) { old, new in
                        let anchor = hoverTime ?? model.playhead
                        let onScreen = lead + CGFloat(anchor * old) - visibleX
                        scroll.scrollTo(x: max(0, lead + CGFloat(anchor * new) - onScreen))
                    }
                }
            }
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .onChange(of: model.playhead) { _, p in follow(p) }
    }

    // MARK: 위쪽 막대: 확대·축소

    private var toolbar: some View {
        HStack(spacing: 8) {
            Text(L("타임라인", "Timeline")).font(.caption.bold()).foregroundStyle(.secondary)
            if let hoverTime {
                Text(fineTimecode(hoverTime)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle(isOn: $snapping) {
                Label(L("붙이기", "Snap"), systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
            }
            .toggleStyle(.button)
            .help(L("끌 때 재생 위치·다른 블록 경계에 붙기", "Snap to the playhead and block edges while dragging"))
            Divider().frame(height: 14)
            Button { model.zoomTimeline(by: 1 / 1.5) } label: { Image(systemName: "minus.magnifyingglass") }
                .help(L("타임라인 축소  ⌘−  (핀치·⌘스크롤도 됨)", "Zoom out  ⌘−  (pinch or ⌘ + scroll too)"))
            Slider(value: Binding(get: { log(model.pixelsPerSecond) }, set: { model.pixelsPerSecond = exp($0) }),
                   in: log(EditorModel.minPPS)...log(EditorModel.maxPPS))
                .frame(width: 140)
                .controlSize(.mini)
            Button { model.zoomTimeline(by: 1.5) } label: { Image(systemName: "plus.magnifyingglass") }
                .help(L("타임라인 확대  ⌘+", "Zoom in  ⌘+"))
            Button(L("전체 보기", "Fit")) { fit(width: visibleWidth) }
                .help(L("타임라인을 창 너비에 맞추기", "Fit the timeline to the window"))
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }

    private func fit(width: CGFloat) {
        let d = max(model.project.outputDuration, 1)
        model.pixelsPerSecond = Double(max(EditorModel.minPPS, min(600, (width - lead * 2 - 20) / CGFloat(d))))
    }

    /// 재생 중 재생 위치가 화면 밖으로 나가면 따라간다
    private func follow(_ p: Double) {
        guard model.isPlaying else { return }
        let px = x(p)
        if px > visibleX + visibleWidth - 40 || px < visibleX {
            scroll.scrollTo(x: max(0, px - 60))
        }
    }

    // MARK: 왼쪽 트랙 이름

    private var labels: some View {
        VStack(alignment: .leading, spacing: gap) {
            Color.clear.frame(height: rulerHeight)
            label(L("영상", "Video"), "film", videoHeight)
            label(L("확대", "Zoom"), "plus.magnifyingglass", zoomHeight)
            label(L("텍스트", "Text"), "textformat", textHeight)
            label(L("가리기", "Hide"), "checkerboard.rectangle", blurHeight)
            label(L("오디오", "Audio"), "music.note", audioHeight)
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .frame(width: labelWidth)
    }

    private func label(_ title: String, _ icon: String, _ height: CGFloat) -> some View {
        Label(title, systemImage: icon)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
            .frame(width: labelWidth - 6, height: height, alignment: .leading)
            .padding(.leading, 6)
    }

    // MARK: 트랙들

    private func lanes(minWidth: CGFloat) -> some View {
        let width = max(minWidth, x(model.project.outputDuration) + 160)
        return ZStack(alignment: .topLeading) {
            // 맨 아래: 블록이 없는 곳(트랙 사이 틈 포함)을 누르거나 끌면 재생 위치가 따라온다
            Color.clear
                .contentShape(Rectangle())
                .gesture(scrubGesture)

            VStack(alignment: .leading, spacing: gap) {
                ruler(width: width)
                videoLane(width: width)
                zoomLane(width: width)
                textLane(width: width)
                blurLane(width: width)
                audioLane(width: width)
            }
            .padding(.top, 6)

            // 마우스를 올린 시간 (회색)
            if let hoverTime {
                Rectangle().fill(Color.primary.opacity(0.25)).frame(width: 1).frame(maxHeight: .infinity)
                    .offset(x: x(hoverTime)).allowsHitTesting(false)
            }
            // 클립을 끌 때 들어갈 자리 (파랑)
            if let insertMarker {
                RoundedRectangle(cornerRadius: 2).fill(Color.accentColor).frame(width: 4, height: videoHeight + 8)
                    .offset(x: x(insertMarker) - 2, y: 6 + rulerHeight + gap - 4).allowsHitTesting(false)
            }
            // 붙은 자리 (노랑)
            if let snapGuide {
                Rectangle().fill(Color.yellow).frame(width: 2).frame(maxHeight: .infinity)
                    .shadow(color: .yellow.opacity(0.8), radius: 4)
                    .offset(x: x(snapGuide) - 1).allowsHitTesting(false)
            }

            // 재생 위치: 빨간 선, 머리는 끌 수 있다
            Rectangle()
                .fill(Color.red)
                .frame(width: 2)
                .frame(maxHeight: .infinity)
                .offset(x: x(model.playhead) - 1)
                .allowsHitTesting(false)
            PlayheadHead()
                .frame(width: 16, height: 14)
                .contentShape(Rectangle())
                .offset(x: x(model.playhead) - 8, y: 0)
                .pointerStyle(.columnResize)
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("lanes"))
                    .onChanged { v in model.seek(to: t(v.location.x)) })
                .help(L("끌어서 재생 위치 옮기기", "Drag to move the playhead"))
        }
        .frame(width: width, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .coordinateSpace(.named("lanes"))
        .onContinuousHover(coordinateSpace: .named("lanes")) { phase in
            switch phase {
            case .active(let p): hoverTime = min(t(p.x), max(model.project.outputDuration, 0))
            case .ended: hoverTime = nil
            }
        }
        // 트랙패드 핀치로 확대·축소
        .simultaneousGesture(MagnifyGesture()
            .onChanged { v in
                if pinchBase == nil { pinchBase = model.pixelsPerSecond }
                model.pixelsPerSecond = min(max((pinchBase ?? 60) * v.magnification, EditorModel.minPPS), EditorModel.maxPPS)
            }
            .onEnded { _ in pinchBase = nil })
    }

    /// 빈 곳을 누르면 고른 것을 풀고, 끌면 재생 위치가 따라온다
    private var scrubGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("lanes"))
            .onChanged { v in
                if v.translation == .zero { model.selection = nil }
                model.seek(to: t(v.location.x))
            }
    }

    /// 눈금: 라벨 사이가 70px 이상이 되도록 간격을 고른다. 누르거나 끌면 그 시간으로 간다
    private func ruler(width: CGFloat) -> some View {
        let steps: [Double] = [1.0 / 60, 1.0 / 30, 0.05, 0.1, 0.25, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600]
        let step = steps.first { $0 * Double(pps) >= 70 } ?? 1200
        let end = t(width)
        return Canvas { ctx, size in
            var tick = 0.0
            while tick <= end {
                let px = x(tick)
                ctx.fill(Path(CGRect(x: px, y: size.height - 6, width: 1, height: 6)), with: .color(.secondary.opacity(0.6)))
                ctx.draw(Text(step < 0.1 ? fineTimecode(tick) : timecode(tick)).font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary),
                         at: CGPoint(x: px + 2, y: 2), anchor: .topLeading)
                tick += step
            }
        }
        .frame(width: width, height: rulerHeight)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("lanes")).onChanged { v in model.seek(to: t(v.location.x)) })
    }

    /// 빈 곳을 누르면 고른 것을 풀고 그 시간으로 간다
    private func laneBackground(width: CGFloat, height: CGFloat, lane: Lane?, hint: String?) -> some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 6)
                .fill(targetedLane == lane && lane != nil ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.035))
            if let hint {
                Text(hint).font(.caption2).foregroundStyle(.tertiary).padding(.leading, 14)
            }
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .gesture(scrubGesture)
    }

    // MARK: 영상 트랙

    private func videoLane(width: CGFloat) -> some View {
        let starts = model.project.outputStarts
        return ZStack(alignment: .topLeading) {
            laneBackground(width: width, height: videoHeight, lane: .video,
                           hint: model.project.clips.isEmpty ? L("라이브러리에서 영상·이미지를 끌어다 놓으세요", "Drag videos or images here from the library") : nil)
            ForEach(Array(model.project.clips.enumerated()), id: \.element.id) { i, clip in
                clipView(clip, start: starts[i], transition: model.project.effectiveTransition(at: i))
            }
        }
        .frame(width: width, height: videoHeight, alignment: .topLeading)
        .dropDestination(for: URL.self) { urls, location in
            handleDrop(urls, at: t(location.x), lane: .video)
        } isTargeted: { targetedLane = $0 ? .video : (targetedLane == .video ? nil : targetedLane) }
    }

    private func clipView(_ clip: Clip, start: Double, transition: Double = 0) -> some View {
        let asset = model.project.asset(clip.assetID)
        let selected = model.selection == .clip(clip.id)
        let w = max(CGFloat(clip.outputDuration) * pps - 2, 6)
        let moving = movingClip == clip.id
        return ZStack(alignment: .topLeading) {
            filmstrip(clip, asset: asset, width: w)
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .center)
            HStack(spacing: 4) {
                Image(systemName: asset?.kind == .image ? "photo" : (asset?.isRecording == true ? "record.circle" : "film"))
                Text(asset?.name ?? L("없는 미디어", "Missing media")).lineLimit(1)
                if abs(clip.speed - 1) > 0.001 { Text(String(format: "%g×", clip.speed)).bold() }
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.top, 4)
            .opacity(w > 50 ? 1 : 0)
            fadeMarks(fadeIn: clip.fadeIn, fadeOut: clip.fadeOut, width: w, height: videoHeight)
            if transition > 0 {
                // 앞 클립과 겹쳐 섞이는 구간
                let tw = CGFloat(transition) * pps
                ZStack {
                    LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)], startPoint: .leading, endPoint: .trailing)
                    Image(systemName: "arrow.left.and.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                        .opacity(tw > 18 ? 1 : 0)
                }
                .frame(width: tw, height: videoHeight)
                .help(L("전환 \(String(format: "%.1f", transition))초", "Transition \(String(format: "%.1f", transition))s"))
            }
        }
        .frame(width: w, height: videoHeight)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(
            selected ? Color.white : (hovered == clip.id ? Color.white.opacity(0.55) : Color.black.opacity(0.25)),
            lineWidth: selected ? 2.5 : (hovered == clip.id ? 1.5 : 1)))
        .overlay(alignment: .leading) {
            // 끌어서 다듬기. 원본 처음을 넘겨 늘리면 느려지고, ⌥를 누르면 자르지 않고 속도만 바꾼다
            trimHandle { delta, first in
                if first || clipOrigin == nil { clipOrigin = clip; model.beginContinuousEdit() }
                guard let origin = clipOrigin else { return }
                let stretch = NSEvent.modifierFlags.contains(.option)
                model.editContinuously { $0.resizeStart(of: origin, byOutput: delta, stretch: stretch) }
            }
        }
        .overlay(alignment: .trailing) {
            trimHandle { delta, first in
                if first || clipOrigin == nil { clipOrigin = clip; model.beginContinuousEdit() }
                guard let origin = clipOrigin else { return }
                let stretch = NSEvent.modifierFlags.contains(.option)
                // 뒤끝이 재생 위치·다른 블록 경계에 가까우면 붙인다
                let originalEnd = start + origin.outputDuration
                let snappedEnd = snap(originalEnd + delta, exclude: clip.id)
                model.editContinuously { $0.resizeEnd(of: origin, byOutput: snappedEnd - originalEnd, stretch: stretch) }
            }
        }
        .onHover { hovered = $0 ? clip.id : (hovered == clip.id ? nil : hovered) }
        .pointerStyle(.grabIdle)
        .shadow(color: .black.opacity(moving ? 0.4 : 0), radius: 8, y: 3)
        .offset(x: x(start) + 1 + (moving ? moveOffset : 0), y: moving ? -4 : 0)
        .zIndex(moving ? 1 : 0)
        .onTapGesture { location in
            model.selection = .clip(clip.id)
            model.seek(to: start + Double(location.x / pps))
        }
        .gesture(
            // 끌어서 순서 바꾸기
            DragGesture(minimumDistance: 6)
                .onChanged { v in
                    movingClip = clip.id
                    moveOffset = v.translation.width
                    model.selection = .clip(clip.id)
                    let center = start + clip.outputDuration / 2 + Double(v.translation.width / pps)
                    let index = model.project.insertionIndex(atOutput: center)
                    let boundaries = model.project.outputStarts + [model.project.videoDuration]
                    let marker = boundaries[min(index, boundaries.count - 1)]
                    if marker != insertMarker { Snap.feedback() }
                    insertMarker = marker
                }
                .onEnded { v in
                    let center = start + clip.outputDuration / 2 + Double(v.translation.width / pps)
                    model.edit { $0.moveClip(clip.id, to: $0.insertionIndex(atOutput: center)) }
                    movingClip = nil
                    moveOffset = 0
                    insertMarker = nil
                }
        )
        .help(L("끌어서 순서 바꾸기 · 양끝을 끌어 다듬기 (끝을 더 늘리면 느려짐, ⌥ 누르고 끌면 속도만 바꾸기)", "Drag to reorder · drag the edges to trim (stretch past the end to slow down, ⌥-drag to change speed only)"))
    }

    /// 클립 길이에 맞춰 썸네일을 이어 붙인다 (이미지는 같은 그림 반복)
    private func filmstrip(_ clip: Clip, asset: MediaAsset?, width: CGFloat) -> some View {
        let frames = asset.flatMap { model.filmstrips[$0.id] } ?? []
        return Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.25)))
            guard !frames.isEmpty, let asset else { return }
            let aspect = asset.height > 0 ? asset.width / asset.height : 16.0 / 9
            let tileW = max(30, size.height * aspect)
            var px: CGFloat = 0
            while px < size.width {
                let index: Int
                if asset.kind == .image || asset.duration <= 0 {
                    index = 0
                } else {
                    let source = clip.start + Double((px + tileW / 2) / pps) * clip.speed
                    index = min(frames.count - 1, max(0, Int(source / asset.duration * Double(frames.count))))
                }
                ctx.draw(Image(decorative: frames[index], scale: 1), in: CGRect(x: px, y: 0, width: tileW, height: size.height))
                px += tileW
            }
        }
        .frame(width: width, height: videoHeight)
    }

    /// 오디오 볼륨 변화 선(위가 100%)과 되풀이 이음매(점선)
    private func levelMarks(_ envelope: [(t: Double, gain: Double)], seams: [Double], width: CGFloat, height: CGFloat) -> some View {
        Canvas { ctx, size in
            for s in seams {
                var p = Path(); p.move(to: CGPoint(x: CGFloat(s) * pps, y: 0)); p.addLine(to: CGPoint(x: CGFloat(s) * pps, y: size.height))
                ctx.stroke(p, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
            guard envelope.count > 1 else { return }
            var p = Path()
            for (i, e) in envelope.enumerated() {
                let pt = CGPoint(x: min(CGFloat(e.t) * pps, size.width), y: 3 + (size.height - 6) * CGFloat(1 - min(max(e.gain, 0), 1)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            ctx.stroke(p, with: .color(.yellow.opacity(0.9)), lineWidth: 1.5)
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }

    private func fadeMarks(fadeIn: Double, fadeOut: Double, width: CGFloat, height: CGFloat) -> some View {
        Canvas { ctx, size in
            if fadeIn > 0.01 {
                let w = min(CGFloat(fadeIn) * pps, size.width / 2)
                var p = Path(); p.move(to: .zero); p.addLine(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: 0, y: size.height)); p.closeSubpath()
                ctx.fill(p, with: .color(.black.opacity(0.35)))
            }
            if fadeOut > 0.01 {
                let w = min(CGFloat(fadeOut) * pps, size.width / 2)
                var p = Path(); p.move(to: CGPoint(x: size.width, y: 0)); p.addLine(to: CGPoint(x: size.width - w, y: 0))
                p.addLine(to: CGPoint(x: size.width, y: size.height)); p.closeSubpath()
                ctx.fill(p, with: .color(.black.opacity(0.35)))
            }
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }

    /// 양끝 손잡이. 끈 거리를 초로 넘긴다 (first는 끌기 시작). 위에 올리면 좌우 크기 조절 커서
    private func trimHandle(_ onDrag: @escaping (Double, Bool) -> Void) -> some View {
        HandleShape()
            .frame(width: 14)
            .contentShape(Rectangle())
            .pointerStyle(.columnResize)
            .highPriorityGesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { v in
                        let first = !handleDragging
                        handleDragging = true
                        onDrag(Double(v.translation.width / pps), first)
                    }
                    .onEnded { _ in
                        handleDragging = false
                        dragOrigin = nil
                        clipOrigin = nil
                        snapGuide = nil
                    }
            )
    }

    // MARK: 확대 트랙

    private func zoomLane(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            laneBackground(width: width, height: zoomHeight, lane: nil,
                           hint: model.project.zooms.isEmpty ? L("Z를 눌러 재생 위치에 확대 넣기", "Press Z to add a zoom at the playhead") : nil)
            ForEach(model.project.zooms) { zoom in
                let x0 = model.project.outputTimeClamped(atSource: zoom.start, asset: zoom.assetID)
                let x1 = model.project.outputTimeClamped(atSource: zoom.end, asset: zoom.assetID)
                if x1 - x0 > 0.01 {
                    // 끌어서 옮기고 양끝으로 길이를 바꾼다 (같은 미디어 클립 위에서만, 재생 위치·클립 경계에 붙는다)
                    timedItem(id: zoom.id, at: x0, duration: x1 - x0, height: zoomHeight,
                              color: Color(red: 0.42, green: 0.27, blue: 0.96).opacity(zoom.isAuto ? 0.7 : 1),
                              selected: model.selection == .zoom(zoom.id),
                              icon: zoom.followsCursor ? "cursorarrow.motionlines" : "plus.magnifyingglass",
                              title: String(format: "%.1f×", zoom.scale),
                              select: {
                                  model.selection = .zoom(zoom.id)
                                  model.seek(to: x0 + 0.01)
                              },
                              move: { newAt in model.editContinuously { $0.moveZoom(zoom.id, toOutputStart: newAt) } },
                              trimStart: { newAt in model.editContinuously { $0.resizeZoom(zoom.id, start: true, toOutput: newAt) } },
                              trimEnd: { newEnd in model.editContinuously { $0.resizeZoom(zoom.id, start: false, toOutput: newEnd - 0.001) } })
                        .help(zoom.isAuto ? L("클릭 자동 확대 · 끌어서 옮기기, 양끝으로 길이 바꾸기", "Auto zoom from clicks · drag to move, drag the edges to resize") : L("확대 · 끌어서 옮기기, 양끝으로 길이 바꾸기", "Zoom · drag to move, drag the edges to resize"))
                }
            }
        }
        .frame(width: width, height: zoomHeight, alignment: .topLeading)
    }

    // MARK: 텍스트 트랙

    private func textLane(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            laneBackground(width: width, height: textHeight, lane: .text,
                           hint: model.project.texts.isEmpty ? L("T를 눌러 재생 위치에 텍스트 넣기", "Press T to add text at the playhead") : nil)
            ForEach(model.project.texts) { text in
                timedItem(id: text.id, at: text.at, duration: text.duration, height: textHeight,
                          color: Color(red: 1.0, green: 0.62, blue: 0.2), selected: model.selection == .text(text.id),
                          icon: "textformat", title: text.text.replacingOccurrences(of: "\n", with: " "),
                          select: { model.selection = .text(text.id) },
                          move: { newAt in model.editContinuously { p in
                              if let i = p.texts.firstIndex(where: { $0.id == text.id }) { p.texts[i].at = newAt }
                          } },
                          trimStart: { newAt in model.editContinuously { p in
                              guard let i = p.texts.firstIndex(where: { $0.id == text.id }) else { return }
                              let end = p.texts[i].end
                              p.texts[i].at = min(newAt, end - 0.2)
                              p.texts[i].duration = end - p.texts[i].at
                          } },
                          trimEnd: { newEnd in model.editContinuously { p in
                              guard let i = p.texts.firstIndex(where: { $0.id == text.id }) else { return }
                              p.texts[i].duration = max(0.2, newEnd - p.texts[i].at)
                          } })
            }
        }
        .frame(width: width, height: textHeight, alignment: .topLeading)
    }

    // MARK: 가리기 트랙

    private func blurLane(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            laneBackground(width: width, height: blurHeight, lane: nil,
                           hint: model.project.blurs.isEmpty ? L("M을 눌러 재생 위치에 모자이크 넣기", "Press M to add a mosaic at the playhead") : nil)
            ForEach(model.project.blurs) { blur in
                timedItem(id: blur.id, at: blur.at, duration: blur.duration, height: blurHeight,
                          color: Color(white: 0.45), selected: model.selection == .blur(blur.id),
                          icon: blur.style == .pixelate ? "checkerboard.rectangle" : "drop.halffull",
                          title: blur.style == .pixelate ? L("모자이크", "Mosaic") : L("흐림", "Blur"),
                          select: {
                              model.selection = .blur(blur.id)
                              if model.playhead < blur.at || model.playhead >= blur.end { model.seek(to: blur.at + 0.05) }
                          },
                          move: { newAt in model.editContinuously { p in
                              if let i = p.blurs.firstIndex(where: { $0.id == blur.id }) { p.blurs[i].at = newAt }
                          } },
                          trimStart: { newAt in model.editContinuously { p in
                              guard let i = p.blurs.firstIndex(where: { $0.id == blur.id }) else { return }
                              let end = p.blurs[i].end
                              p.blurs[i].at = min(newAt, end - 0.3)
                              p.blurs[i].duration = end - p.blurs[i].at
                          } },
                          trimEnd: { newEnd in model.editContinuously { p in
                              guard let i = p.blurs.firstIndex(where: { $0.id == blur.id }) else { return }
                              p.blurs[i].duration = max(0.3, newEnd - p.blurs[i].at)
                          } })
            }
        }
        .frame(width: width, height: blurHeight, alignment: .topLeading)
    }

    // MARK: 오디오 트랙

    private func audioLane(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            laneBackground(width: width, height: audioHeight, lane: .audio,
                           hint: model.project.audioClips.isEmpty ? L("배경음악·효과음을 끌어다 놓으세요", "Drop music or sound effects here") : nil)
            ForEach(model.project.audioClips) { clip in
                let name = model.project.asset(clip.assetID)?.name ?? L("없는 미디어", "Missing media")
                timedItem(id: clip.id, at: clip.at, duration: clip.duration, height: audioHeight,
                          color: Color(red: 0.12, green: 0.65, blue: 0.6), selected: model.selection == .audio(clip.id),
                          icon: "waveform", title: name,
                          select: { model.selection = .audio(clip.id) },
                          move: { newAt in model.editContinuously { $0.moveAudio(clip.id, to: newAt) } },
                          trimStart: { newAt in model.editContinuously { $0.trimAudioStart(clip.id, to: clip.start + (newAt - clip.at)) } },
                          trimEnd: { newEnd in model.editContinuously { $0.trimAudioEnd(clip.id, to: clip.start + (newEnd - clip.at)) } },
                          fadeIn: clip.fadeIn, fadeOut: clip.fadeOut,
                          envelope: clip.levels.isEmpty ? [] : clip.gainPoints,
                          seams: clip.pieces.dropFirst().map(\.offset))
            }
        }
        .frame(width: width, height: audioHeight, alignment: .topLeading)
        .dropDestination(for: URL.self) { urls, location in
            handleDrop(urls, at: t(location.x), lane: .audio)
        } isTargeted: { targetedLane = $0 ? .audio : (targetedLane == .audio ? nil : targetedLane) }
    }

    /// 텍스트·오디오처럼 시간 위에 자유롭게 놓이는 조각: 끌어서 옮기고, 양끝으로 다듬는다 (재생 위치·클립 경계에 붙는다)
    private func timedItem(id: UUID, at: Double, duration: Double, height: CGFloat, color: Color, selected: Bool,
                           icon: String, title: String, select: @escaping () -> Void,
                           move: @escaping (Double) -> Void, trimStart: @escaping (Double) -> Void, trimEnd: @escaping (Double) -> Void,
                           fadeIn: Double = 0, fadeOut: Double = 0,
                           envelope: [(t: Double, gain: Double)] = [], seams: [Double] = []) -> some View {
        let w = max(CGFloat(duration) * pps - 2, 8)
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 6).fill(color.opacity(selected ? 1 : 0.8))
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(title).lineLimit(1)
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .opacity(w > 40 ? 1 : 0)
            fadeMarks(fadeIn: fadeIn, fadeOut: fadeOut, width: w, height: height)
            if !envelope.isEmpty || !seams.isEmpty { levelMarks(envelope, seams: seams, width: w, height: height) }
        }
        .frame(width: w, height: height)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(
            selected ? Color.white : (hovered == id ? Color.white.opacity(0.6) : Color.clear), lineWidth: 2))
        .onHover { hovered = $0 ? id : (hovered == id ? nil : hovered) }
        .pointerStyle(.grabIdle)
        .overlay(alignment: .leading) {
            trimHandle { delta, first in
                if first || dragOrigin == nil { dragOrigin = at; model.beginContinuousEdit() }
                trimStart(snap((dragOrigin ?? at) + delta, exclude: id))
            }
        }
        .overlay(alignment: .trailing) {
            trimHandle { delta, first in
                if first || dragOrigin == nil { dragOrigin = at + duration; model.beginContinuousEdit() }
                trimEnd(snap((dragOrigin ?? at + duration) + delta, exclude: id))
            }
        }
        .offset(x: x(at) + 1)
        .onTapGesture { select() }
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { v in
                    if dragOrigin == nil { dragOrigin = at; model.beginContinuousEdit(); select() }
                    let raw = (dragOrigin ?? at) + Double(v.translation.width / pps)
                    // 시작이나 끝 중 가까운 쪽을 붙인다
                    let snappedStart = snap(raw, exclude: id, show: false)
                    let snappedEnd = snap(raw + duration, exclude: id, show: false) - duration
                    let useStart = abs(snappedStart - raw) <= abs(snappedEnd - raw)
                    let value = useStart ? snappedStart : snappedEnd
                    // 붙었으면 붙은 쪽 경계에 안내선
                    let edge = useStart ? value : value + duration
                    showSnap(abs(value - raw) > 1e-9 ? edge : nil)
                    move(value)
                }
                .onEnded { _ in dragOrigin = nil; snapGuide = nil }
        )
    }

    /// 붙을 수 있는 시간들: 0, 재생 위치, 클립 경계, 텍스트·가리기·오디오·확대의 양끝 (exclude 항목은 뺀다)
    private func snapPoints(exclude: UUID?) -> [Double] {
        let p = model.project
        var points = [0, model.playhead]
        var acc = 0.0
        for c in p.clips {
            if c.id != exclude { points.append(acc); points.append(acc + c.outputDuration) }
            acc += c.outputDuration
        }
        for x in p.texts where x.id != exclude { points += [x.at, x.end] }
        for b in p.blurs where b.id != exclude { points += [b.at, b.end] }
        for a in p.audioClips where a.id != exclude { points += [a.at, a.outputEnd] }
        for z in p.zooms where z.id != exclude {
            points += [p.outputTimeClamped(atSource: z.start, asset: z.assetID), p.outputTimeClamped(atSource: z.end, asset: z.assetID)]
        }
        return points
    }

    /// 화면에서 8px 안에 붙을 곳이 있으면 거기로 옮긴다. show면 노란 안내선과 진동으로 알린다
    private func snap(_ value: Double, exclude: UUID? = nil, show: Bool = true) -> Double {
        guard snapping else {
            if show { showSnap(nil) }
            return max(0, value)
        }
        let threshold = Double(8 / pps)
        let best = snapPoints(exclude: exclude).min { abs($0 - value) < abs($1 - value) }
        if let best, abs(best - value) <= threshold {
            if show { showSnap(best) }
            return best
        }
        if show { showSnap(nil) }
        return max(0, value)
    }

    /// 안내선을 바꾸고, 새로 붙는 순간에만 트랙패드를 딸깍 울린다
    private func showSnap(_ t: Double?) {
        if let t, snapGuide.map({ abs($0 - t) > 1e-9 }) ?? true { Snap.feedback() }
        snapGuide = t
    }

    // MARK: 끌어다 놓기

    private func handleDrop(_ urls: [URL], at time: Double, lane: Lane) -> Bool {
        let assetIDs = urls.compactMap(AssetDrag.id(from:))
        let files = urls.filter { AssetDrag.id(from: $0) == nil }
        for id in assetIDs { place(id, at: time, lane: lane) }
        if !files.isEmpty {
            Task {
                let ids = await model.importFiles(files)
                for id in ids { place(id, at: time, lane: lane) }
            }
        }
        return !urls.isEmpty
    }

    private func place(_ id: UUID, at time: Double, lane: Lane) {
        guard let a = model.project.asset(id) else { return }
        if lane == .audio, a.kind != .image {
            model.addSoundToTimeline(id, atOutput: time)
        } else {
            model.addToTimeline(id, atOutput: time)
        }
    }
}

/// 양끝 손잡이 모양: 흰 막대 두 줄 (좌우로 끌 수 있다는 표시)
private struct HandleShape: View {
    @State private var hovering = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.white.opacity(hovering ? 1 : 0.85))
                .frame(width: hovering ? 7 : 5)
                .padding(.vertical, 9)
            VStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { _ in Capsule().fill(Color.black.opacity(0.35)).frame(width: 3, height: 1.5) }
            }
            .opacity(hovering ? 1 : 0)
        }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.1), value: hovering)
    }
}

/// 붙이기 알림: 트랙패드 진동 (진동이 없는 기기에서는 아무 일도 없다)
enum Snap {
    static func feedback() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}

/// 재생 위치 머리 (아래로 뾰족한 빨간 오각형)
private struct PlayheadHead: View {
    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            p.move(to: CGPoint(x: 1, y: 0)); p.addLine(to: CGPoint(x: size.width - 1, y: 0))
            p.addLine(to: CGPoint(x: size.width - 1, y: size.height * 0.55)); p.addLine(to: CGPoint(x: size.width / 2, y: size.height))
            p.addLine(to: CGPoint(x: 1, y: size.height * 0.55)); p.closeSubpath()
            ctx.fill(p, with: .color(.red))
        }
    }
}

/// 많이 확대했을 때 쓰는 0.01초 단위 시간
func fineTimecode(_ t: Double) -> String {
    let t = max(0, t.isFinite ? t : 0)
    let m = Int(t) / 60, s = Int(t) % 60, c = Int((t - floor(t)) * 100)
    return String(format: "%d:%02d.%02d", m, s, c)
}
