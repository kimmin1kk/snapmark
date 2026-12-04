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
                }
            }
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .onChange(of: model.playhead) { _, p in follow(p) }
    }

    // MARK: 위쪽 막대: 확대·축소

    private var toolbar: some View {
        HStack(spacing: 8) {
            Text("타임라인").font(.caption.bold()).foregroundStyle(.secondary)
            Spacer()
            Button { model.zoomTimeline(by: 1 / 1.5) } label: { Image(systemName: "minus.magnifyingglass") }
                .help("타임라인 축소  ⌘−")
            Slider(value: Binding(get: { log(model.pixelsPerSecond) }, set: { model.pixelsPerSecond = exp($0) }),
                   in: log(4)...log(600))
                .frame(width: 140)
                .controlSize(.mini)
            Button { model.zoomTimeline(by: 1.5) } label: { Image(systemName: "plus.magnifyingglass") }
                .help("타임라인 확대  ⌘+")
            Button("전체 보기") { fit(width: visibleWidth) }
                .help("타임라인을 창 너비에 맞추기")
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }

    private func fit(width: CGFloat) {
        let d = max(model.project.outputDuration, 1)
        model.pixelsPerSecond = Double(max(4, min(600, (width - lead * 2 - 20) / CGFloat(d))))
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
            label("영상", "film", videoHeight)
            label("확대", "plus.magnifyingglass", zoomHeight)
            label("텍스트", "textformat", textHeight)
            label("가리기", "checkerboard.rectangle", blurHeight)
            label("오디오", "music.note", audioHeight)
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
            VStack(alignment: .leading, spacing: gap) {
                ruler(width: width)
                videoLane(width: width)
                zoomLane(width: width)
                textLane(width: width)
                blurLane(width: width)
                audioLane(width: width)
            }
            .padding(.top, 6)

            // 재생 위치
            Rectangle()
                .fill(Color.red)
                .frame(width: 2)
                .frame(maxHeight: .infinity)
                .offset(x: x(model.playhead) - 1)
                .allowsHitTesting(false)
            Path { p in
                let px = x(model.playhead)
                p.move(to: CGPoint(x: px - 6, y: 2)); p.addLine(to: CGPoint(x: px + 6, y: 2)); p.addLine(to: CGPoint(x: px, y: 10))
            }
            .fill(Color.red)
            .allowsHitTesting(false)
        }
        .frame(width: width, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// 눈금: 라벨 사이가 70px 이상이 되도록 간격을 고른다. 누르거나 끌면 그 시간으로 간다
    private func ruler(width: CGFloat) -> some View {
        let steps: [Double] = [0.1, 0.25, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600]
        let step = steps.first { $0 * Double(pps) >= 70 } ?? 1200
        let end = t(width)
        return Canvas { ctx, size in
            var tick = 0.0
            while tick <= end {
                let px = x(tick)
                ctx.fill(Path(CGRect(x: px, y: size.height - 6, width: 1, height: 6)), with: .color(.secondary.opacity(0.6)))
                ctx.draw(Text(timecode(tick)).font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary),
                         at: CGPoint(x: px + 2, y: 2), anchor: .topLeading)
                tick += step
            }
        }
        .frame(width: width, height: rulerHeight)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { v in model.seek(to: t(v.location.x)) })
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
        .onTapGesture { location in
            model.selection = nil
            model.seek(to: t(location.x))
        }
    }

    // MARK: 영상 트랙

    private func videoLane(width: CGFloat) -> some View {
        let starts = model.project.outputStarts
        return ZStack(alignment: .topLeading) {
            laneBackground(width: width, height: videoHeight, lane: .video,
                           hint: model.project.clips.isEmpty ? "라이브러리에서 영상·이미지를 끌어다 놓으세요" : nil)
            ForEach(Array(model.project.clips.enumerated()), id: \.element.id) { i, clip in
                clipView(clip, start: starts[i])
            }
        }
        .frame(width: width, height: videoHeight, alignment: .topLeading)
        .dropDestination(for: URL.self) { urls, location in
            handleDrop(urls, at: t(location.x), lane: .video)
        } isTargeted: { targetedLane = $0 ? .video : (targetedLane == .video ? nil : targetedLane) }
    }

    private func clipView(_ clip: Clip, start: Double) -> some View {
        let asset = model.project.asset(clip.assetID)
        let selected = model.selection == .clip(clip.id)
        let w = max(CGFloat(clip.outputDuration) * pps - 2, 6)
        let moving = movingClip == clip.id
        return ZStack(alignment: .topLeading) {
            filmstrip(clip, asset: asset, width: w)
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .center)
            HStack(spacing: 4) {
                Image(systemName: asset?.kind == .image ? "photo" : (asset?.isRecording == true ? "record.circle" : "film"))
                Text(asset?.name ?? "없는 미디어").lineLimit(1)
                if abs(clip.speed - 1) > 0.001 { Text(String(format: "%g×", clip.speed)).bold() }
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.top, 4)
            .opacity(w > 50 ? 1 : 0)
            fadeMarks(fadeIn: clip.fadeIn, fadeOut: clip.fadeOut, width: w, height: videoHeight)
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
                model.editContinuously { $0.resizeEnd(of: origin, byOutput: delta, stretch: stretch) }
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
                }
                .onEnded { v in
                    let center = start + clip.outputDuration / 2 + Double(v.translation.width / pps)
                    model.edit { $0.moveClip(clip.id, to: $0.insertionIndex(atOutput: center)) }
                    movingClip = nil
                    moveOffset = 0
                }
        )
        .help("끌어서 순서 바꾸기 · 양끝을 끌어 다듬기 (끝을 더 늘리면 느려짐, ⌥ 누르고 끌면 속도만 바꾸기)")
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
                    }
            )
    }

    // MARK: 확대 트랙

    private func zoomLane(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            laneBackground(width: width, height: zoomHeight, lane: nil,
                           hint: model.project.zooms.isEmpty ? "Z를 눌러 재생 위치에 확대 넣기" : nil)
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
                        .help(zoom.isAuto ? "클릭 자동 확대 · 끌어서 옮기기, 양끝으로 길이 바꾸기" : "확대 · 끌어서 옮기기, 양끝으로 길이 바꾸기")
                }
            }
        }
        .frame(width: width, height: zoomHeight, alignment: .topLeading)
    }

    // MARK: 텍스트 트랙

    private func textLane(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            laneBackground(width: width, height: textHeight, lane: .text,
                           hint: model.project.texts.isEmpty ? "T를 눌러 재생 위치에 텍스트 넣기" : nil)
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
                           hint: model.project.blurs.isEmpty ? "M을 눌러 재생 위치에 모자이크 넣기" : nil)
            ForEach(model.project.blurs) { blur in
                timedItem(id: blur.id, at: blur.at, duration: blur.duration, height: blurHeight,
                          color: Color(white: 0.45), selected: model.selection == .blur(blur.id),
                          icon: blur.style == .pixelate ? "checkerboard.rectangle" : "drop.halffull",
                          title: blur.style == .pixelate ? "모자이크" : "흐림",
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
                           hint: model.project.audioClips.isEmpty ? "배경음악·효과음을 끌어다 놓으세요" : nil)
            ForEach(model.project.audioClips) { clip in
                let name = model.project.asset(clip.assetID)?.name ?? "없는 미디어"
                timedItem(id: clip.id, at: clip.at, duration: clip.duration, height: audioHeight,
                          color: Color(red: 0.12, green: 0.65, blue: 0.6), selected: model.selection == .audio(clip.id),
                          icon: "waveform", title: name,
                          select: { model.selection = .audio(clip.id) },
                          move: { newAt in model.editContinuously { $0.moveAudio(clip.id, to: newAt) } },
                          trimStart: { newAt in model.editContinuously { $0.trimAudioStart(clip.id, to: clip.start + (newAt - clip.at)) } },
                          trimEnd: { newEnd in model.editContinuously { $0.trimAudioEnd(clip.id, to: clip.start + (newEnd - clip.at)) } },
                          fadeIn: clip.fadeIn, fadeOut: clip.fadeOut)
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
                           fadeIn: Double = 0, fadeOut: Double = 0) -> some View {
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
        }
        .frame(width: w, height: height)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(
            selected ? Color.white : (hovered == id ? Color.white.opacity(0.6) : Color.clear), lineWidth: 2))
        .onHover { hovered = $0 ? id : (hovered == id ? nil : hovered) }
        .pointerStyle(.grabIdle)
        .overlay(alignment: .leading) {
            trimHandle { delta, first in
                if first || dragOrigin == nil { dragOrigin = at; model.beginContinuousEdit() }
                trimStart(snap((dragOrigin ?? at) + delta))
            }
        }
        .overlay(alignment: .trailing) {
            trimHandle { delta, first in
                if first || dragOrigin == nil { dragOrigin = at + duration; model.beginContinuousEdit() }
                trimEnd(snap((dragOrigin ?? at + duration) + delta))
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
                    let snappedStart = snap(raw)
                    let snappedEnd = snap(raw + duration) - duration
                    move(abs(snappedStart - raw) <= abs(snappedEnd - raw) ? snappedStart : snappedEnd)
                }
                .onEnded { _ in dragOrigin = nil }
        )
    }

    /// 재생 위치·클립 경계·텍스트 끝에 8px 안이면 붙인다
    private func snap(_ value: Double) -> Double {
        var points = [0, model.playhead]
        var acc = 0.0
        for c in model.project.clips { acc += c.outputDuration; points.append(acc) }
        points += model.project.texts.flatMap { [$0.at, $0.end] }
        let threshold = Double(8 / pps)
        let best = points.min { abs($0 - value) < abs($1 - value) } ?? value
        return abs(best - value) <= threshold ? best : max(0, value)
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
