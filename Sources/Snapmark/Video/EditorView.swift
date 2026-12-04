import AVKit
import SnapmarkCore
import SwiftUI

// MARK: - 전체 배치

@available(macOS 26.0, *)
struct EditorView: View {
    @Bindable var model: EditorModel

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                PlayerView(player: model.player)
                    .background(Color.black)
                TransportBar(model: model)
                Divider()
                TimelineView(model: model)
                    .frame(height: 150)
            }
            Divider()
            InspectorView(model: model)
                .frame(width: 290)
        }
        .frame(minWidth: 980, minHeight: 640)
    }
}

/// AVKit 플레이어 화면 (조작 막대 없이 영상만)
@available(macOS 26.0, *)
struct PlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        v.player = player
        v.controlsStyle = .none
        v.videoGravity = .resizeAspect
        return v
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player { nsView.player = player }
    }
}

// MARK: - 재생 막대

@available(macOS 26.0, *)
struct TransportBar: View {
    @Bindable var model: EditorModel

    var body: some View {
        HStack(spacing: 14) {
            Button { model.togglePlay() } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill").frame(width: 18)
            }
            .help("재생 / 일시 정지  Space")

            Text("\(timecode(model.playhead)) / \(timecode(model.project.outputDuration))")
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.secondary)

            Spacer()

            Button { model.splitAtPlayhead() } label: { Label("나누기", systemImage: "scissors") }
                .help("재생 위치에서 클립 나누기  S")
            Button { model.addZoomAtPlayhead() } label: { Label("확대", systemImage: "plus.magnifyingglass") }
                .help("재생 위치에 확대 넣기  Z")
            Button { model.deleteSelection() } label: { Label("삭제", systemImage: "trash") }
                .help("고른 클립이나 확대 지우기  ⌫")
                .disabled(model.selectedClip == nil && model.selectedZoom == nil)
            Divider().frame(height: 18)
            Button { model.undo() } label: { Image(systemName: "arrow.uturn.backward") }.help("실행 취소  ⌘Z")
            Button { model.redo() } label: { Image(systemName: "arrow.uturn.forward") }.help("다시 실행  ⇧⌘Z")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

func timecode(_ t: Double) -> String {
    let t = max(0, t.isFinite ? t : 0)
    let m = Int(t) / 60, s = Int(t) % 60, d = Int((t - floor(t)) * 10)
    return String(format: "%d:%02d.%d", m, s, d)
}

// MARK: - 타임라인

@available(macOS 26.0, *)
struct TimelineView: View {
    @Bindable var model: EditorModel
    /// 끌기 시작할 때의 원본 시간 (클립 앞/뒤 끝 다듬기)
    @State private var dragOrigin: Double?

    private let rulerHeight: CGFloat = 22
    private let clipHeight: CGFloat = 52
    private let zoomHeight: CGFloat = 26
    private let inset: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width - inset * 2, 10)
            let duration = max(model.project.outputDuration, 0.1)
            let pps = width / duration // 1초당 픽셀

            ZStack(alignment: .topLeading) {
                Color(nsColor: .underPageBackgroundColor)

                VStack(alignment: .leading, spacing: 6) {
                    ruler(width: width, duration: duration, pps: pps)
                    clipLane(pps: pps)
                    zoomLane(pps: pps)
                }
                .padding(.horizontal, inset)
                .padding(.top, 8)

                // 재생 위치
                Rectangle()
                    .fill(Color.red)
                    .frame(width: 2, height: geo.size.height - 8)
                    .offset(x: inset + model.playhead * pps - 1, y: 4)
                    .allowsHitTesting(false)
            }
        }
    }

    // 눈금: 라벨 사이가 70px 이상이 되도록 간격을 고른다
    private func ruler(width: CGFloat, duration: Double, pps: CGFloat) -> some View {
        let steps: [Double] = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300]
        let step = steps.first { $0 * pps >= 70 } ?? 600
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.clear)
            ForEach(Array(stride(from: 0.0, through: duration, by: step)), id: \.self) { t in
                VStack(alignment: .leading, spacing: 1) {
                    Text(timecode(t)).font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary)
                    Rectangle().fill(Color.secondary.opacity(0.5)).frame(width: 1, height: 5)
                }
                .offset(x: t * pps)
            }
        }
        .frame(width: width, height: rulerHeight, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { v in model.seek(to: v.location.x / pps) })
    }

    private func clipLane(pps: CGFloat) -> some View {
        let starts = model.project.outputStarts
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(height: clipHeight)
                .contentShape(Rectangle())
                .onTapGesture { location in
                    model.seek(to: location.x / pps)
                }
            ForEach(Array(model.project.clips.enumerated()), id: \.element.id) { i, clip in
                clipView(clip, x: starts[i] * pps, width: clip.outputDuration * pps, pps: pps)
            }
        }
        .frame(height: clipHeight)
    }

    private func clipView(_ clip: Clip, x: CGFloat, width: CGFloat, pps: CGFloat) -> some View {
        let selected = model.selectedClip == clip.id
        return ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(LinearGradient(colors: [Color(red: 0.98, green: 0.45, blue: 0.40), Color(red: 0.55, green: 0.33, blue: 0.95)],
                                     startPoint: .leading, endPoint: .trailing).opacity(selected ? 1 : 0.75))
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(selected ? Color.white : Color.clear, lineWidth: 2)
            HStack(spacing: 4) {
                if abs(clip.speed - 1) > 0.001 {
                    Text(String(format: "%.2g×", clip.speed)).font(.caption.bold())
                }
                Text(timecode(clip.outputDuration)).font(.caption2.monospacedDigit())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .opacity(width > 60 ? 1 : 0)
        }
        .frame(width: max(width - 2, 4), height: clipHeight)
        .overlay(alignment: .leading) { trimHandle(clip, edge: .leading, pps: pps) }
        .overlay(alignment: .trailing) { trimHandle(clip, edge: .trailing, pps: pps) }
        .offset(x: x + 1)
        .onTapGesture { location in
            model.selectedClip = clip.id
            model.selectedZoom = nil
            model.seek(to: (x + location.x) / pps)
        }
    }

    /// 클립 앞·뒤 끝을 끌어 다듬는 손잡이
    private func trimHandle(_ clip: Clip, edge: HorizontalEdge, pps: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Color.white.opacity(0.85))
            .frame(width: 6, height: clipHeight - 18)
            .padding(.horizontal, 3)
            .contentShape(Rectangle().inset(by: -6))
            .onHover { inside in (inside ? NSCursor.resizeLeftRight : NSCursor.arrow).set() }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { v in
                        if dragOrigin == nil {
                            dragOrigin = edge == .leading ? clip.start : clip.end
                            model.beginContinuousEdit()
                        }
                        let delta = v.translation.width / pps * clip.speed
                        let target = dragOrigin! + delta
                        model.editContinuously { p in
                            if edge == .leading { p.trimStart(of: clip.id, to: target) } else { p.trimEnd(of: clip.id, to: target) }
                        }
                    }
                    .onEnded { _ in dragOrigin = nil }
            )
    }

    private func zoomLane(pps: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(height: zoomHeight)
            ForEach(model.project.zooms) { zoom in
                let x0 = model.project.outputTimeClamped(atSource: zoom.start)
                let x1 = model.project.outputTimeClamped(atSource: zoom.end)
                if x1 - x0 > 0.01 {
                    let selected = model.selectedZoom == zoom.id
                    HStack(spacing: 3) {
                        Image(systemName: zoom.followsCursor ? "cursorarrow.motionlines" : "plus.magnifyingglass")
                        Text(String(format: "%.1f×", zoom.scale))
                    }
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .frame(width: max((x1 - x0) * pps - 2, 4), height: zoomHeight)
                    .background(
                        Capsule().fill(Color(red: 0.42, green: 0.27, blue: 0.96).opacity(zoom.isAuto ? 0.6 : 0.9))
                    )
                    .overlay(Capsule().strokeBorder(selected ? Color.white : Color.clear, lineWidth: 2))
                    .offset(x: x0 * pps + 1)
                    .onTapGesture {
                        model.selectedZoom = zoom.id
                        model.selectedClip = nil
                        model.seek(to: x0 + 0.01)
                    }
                    .help(zoom.isAuto ? "클릭 자동 확대" : "직접 넣은 확대")
                }
            }
        }
        .frame(height: zoomHeight)
    }
}

// MARK: - 오른쪽 설정

@available(macOS 26.0, *)
struct InspectorView: View {
    @Bindable var model: EditorModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                backgroundSection
                Divider()
                zoomSection
                if let id = model.selectedClip, let clip = model.project.clips.first(where: { $0.id == id }) {
                    Divider()
                    clipSection(clip)
                }
                Divider()
                audioSection
                Divider()
                exportSection
            }
            .padding(16)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // 배경·여백·모서리·그림자
    private var backgroundSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("배경", systemImage: "square.on.square")
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 8), count: 6), spacing: 8) {
                swatch(selected: model.project.look.background == .none) {
                    ZStack {
                        Color.black
                        Image(systemName: "nosign").font(.caption).foregroundStyle(.white.opacity(0.7))
                    }
                } action: {
                    model.edit { $0.look.background = .none }
                }
                ForEach(Backgrounds.gradients.indices, id: \.self) { i in
                    let (a, b) = Backgrounds.gradients[i]
                    swatch(selected: model.project.look.background == .gradient(i)) {
                        LinearGradient(colors: [color(a), color(b)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    } action: {
                        model.edit { p in
                            if p.look.isPlain { p.look = .styled }
                            p.look.background = .gradient(i)
                        }
                    }
                }
                ColorPicker("", selection: solidBinding, supportsOpacity: false)
                    .labelsHidden()
                    .frame(width: 30, height: 30)
                    .help("단색 배경")
            }
            slider("여백", value: lookBinding(\.padding), range: 0...0.25, format: { "\(Int($0 * 100))%" })
            slider("둥근 모서리", value: lookBinding(\.cornerRadius), range: 0...0.08, format: { "\(Int($0 * 1000) / 10)" })
            slider("그림자", value: lookBinding(\.shadow), range: 0...1, format: { "\(Int($0 * 100))%" })
        }
    }

    // 확대
    private var zoomSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("확대", systemImage: "plus.magnifyingglass")
            let autos = model.project.zooms.filter(\.isAuto).count
            Text(model.cursor.clicks.isEmpty
                 ? "녹화 중 클릭 기록이 없습니다. Z로 직접 넣을 수 있어요."
                 : "클릭 \(model.cursor.clicks.count)번 → 자동 확대 \(autos)개")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("자동 확대 다시 만들기") { model.regenerateAutoZooms() }
                    .disabled(model.cursor.clicks.isEmpty)
                Button("자동 확대 지우기") { model.removeAutoZooms() }
                    .disabled(autos == 0)
            }
            .controlSize(.small)

            if let id = model.selectedZoom, let zoom = model.project.zooms.first(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("고른 확대").font(.caption.bold())
                    slider("배율", value: zoomBinding(id, \.scale), range: 1.2...4, format: { String(format: "%.1f×", $0) })
                    Toggle("커서 따라가기", isOn: zoomBinding(id, \.followsCursor))
                        .disabled(model.cursor.samples.isEmpty)
                    if !zoom.followsCursor {
                        slider("가로 위치", value: zoomCenterBinding(id, x: true), range: 0...1, format: { "\(Int($0 * 100))%" })
                        slider("세로 위치", value: zoomCenterBinding(id, x: false), range: 0...1, format: { "\(Int($0 * 100))%" })
                    }
                    slider("길이", value: zoomLengthBinding(id), range: 0.5...15, format: { String(format: "%.1f초", $0) })
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
            }
        }
    }

    private func clipSection(_ clip: Clip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("고른 클립", systemImage: "film")
            Picker("속도", selection: Binding(
                get: { clip.speed },
                set: { v in model.edit { $0.setSpeed(v, for: clip.id) } }
            )) {
                ForEach([0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4], id: \.self) { s in
                    Text(String(format: "%g×", s)).tag(s)
                }
            }
            Text("원본 \(timecode(clip.start)) – \(timecode(clip.end))").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var audioSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("소리", systemImage: "speaker.wave.2")
            Toggle("음소거", isOn: Binding(get: { model.project.muted }, set: { v in model.edit { $0.muted = v } }))
            slider("볼륨", value: Binding(get: { model.project.volume }, set: { v in model.editContinuously { $0.volume = v } }),
                   range: 0...2, format: { "\(Int($0 * 100))%" })
                .disabled(model.project.muted)
        }
    }

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("내보내기", systemImage: "square.and.arrow.up")
            Picker("형식", selection: $model.exportFormat) {
                ForEach(ExportFormat.allCases) { Text($0.title).tag($0) }
            }
            Picker("해상도", selection: $model.exportResolution) {
                ForEach(ExportResolution.allCases) { Text($0.title).tag($0) }
            }
            if let p = model.exportProgress {
                ProgressView(value: p) { Text("내보내는 중… \(Int(p * 100))%").font(.caption) }
            } else {
                Button {
                    model.export()
                } label: {
                    Label("내보내기  ⌘E", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            if let url = model.exportedURL {
                Button("Finder에서 보기: \(url.lastPathComponent)") { model.revealExport() }
                    .buttonStyle(.link)
                    .font(.caption)
            }
            if let message = model.errorMessage {
                Text(message).font(.caption).foregroundStyle(.red)
            }
        }
    }

    // MARK: 도우미

    private func sectionTitle(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage).font(.headline)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Text(format(value.wrappedValue)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            // 슬라이더를 잡을 때 한 번만 실행 취소 지점을 남긴다
            Slider(value: value, in: range) { editing in
                if editing { model.beginContinuousEdit() }
            }
        }
    }

    private func swatch<Content: View>(selected: Bool, @ViewBuilder content: () -> Content, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            content()
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(selected ? Color.accentColor : Color.black.opacity(0.15),
                                                                        lineWidth: selected ? 2.5 : 1))
        }
        .buttonStyle(.plain)
    }

    private func color(_ c: RGBA) -> Color { Color(red: c.r, green: c.g, blue: c.b) }

    private func lookBinding(_ key: WritableKeyPath<Look, Double>) -> Binding<Double> {
        Binding(get: { model.project.look[keyPath: key] },
                set: { v in model.editContinuously { $0.look[keyPath: key] = v } })
    }

    private var solidBinding: Binding<Color> {
        Binding(
            get: {
                if case .solid(let c) = model.project.look.background { return color(c) }
                return .white
            },
            set: { newColor in
                guard let rgba = RGBA(NSColor(newColor)) else { return }
                model.editContinuously { p in
                    if p.look.isPlain { p.look = .styled }
                    p.look.background = .solid(rgba)
                }
            }
        )
    }

    private func zoomBinding<T>(_ id: UUID, _ key: WritableKeyPath<ZoomSegment, T>) -> Binding<T> {
        Binding(
            get: { model.project.zooms.first { $0.id == id }![keyPath: key] },
            set: { v in
                model.editContinuously { p in
                    if let i = p.zooms.firstIndex(where: { $0.id == id }) {
                        p.zooms[i][keyPath: key] = v
                        p.zooms[i].isAuto = false // 손댄 자동 확대는 직접 넣은 것으로 바뀐다
                    }
                }
            }
        )
    }

    private func zoomCenterBinding(_ id: UUID, x: Bool) -> Binding<Double> {
        Binding(
            get: {
                let c = model.project.zooms.first { $0.id == id }?.center ?? CGPoint(x: 0.5, y: 0.5)
                return x ? c.x : c.y
            },
            set: { v in
                model.editContinuously { p in
                    guard let i = p.zooms.firstIndex(where: { $0.id == id }) else { return }
                    if x { p.zooms[i].center.x = v } else { p.zooms[i].center.y = v }
                    p.zooms[i].isAuto = false
                }
            }
        )
    }

    private func zoomLengthBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                guard let z = model.project.zooms.first(where: { $0.id == id }) else { return 2 }
                return z.end - z.start
            },
            set: { v in
                model.editContinuously { p in
                    guard let i = p.zooms.firstIndex(where: { $0.id == id }) else { return }
                    p.zooms[i].end = min(p.zooms[i].start + v, p.sourceDuration)
                    p.zooms[i].isAuto = false
                }
            }
        )
    }
}
