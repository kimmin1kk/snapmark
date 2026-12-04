import SnapmarkCore
import SwiftUI

/// 오른쪽 설정: 고른 것(클립·텍스트·오디오·확대)에 맞는 설정, 아무것도 안 골랐으면 프로젝트 설정. 내보내기는 늘 아래
@available(macOS 26.0, *)
struct InspectorView: View {
    @Bindable var model: EditorModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch model.selection {
                    case .clip(let id):
                        if let clip = model.project.clips.first(where: { $0.id == id }) { clipSection(clip) }
                    case .text(let id):
                        if model.project.texts.contains(where: { $0.id == id }) { textSection(id) }
                    case .audio(let id):
                        if let clip = model.project.audioClips.first(where: { $0.id == id }) { audioSection(clip) }
                    case .zoom(let id):
                        if model.project.zooms.contains(where: { $0.id == id }) { zoomSection(id) }
                    case .asset(let id):
                        if let asset = model.project.asset(id) { assetSection(asset) }
                    case .blur(let id):
                        if let blur = model.project.blurs.first(where: { $0.id == id }) { blurSection(blur) }
                    case nil:
                        projectSection
                    }
                }
                .padding(16)
            }
            Divider()
            exportSection.padding(16)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func header(_ title: String, _ icon: String, back: Bool = true) -> some View {
        HStack {
            Label(title, systemImage: icon).font(.headline)
            Spacer()
            if back {
                Button { model.selection = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.borderless)
                    .help("선택 풀기 (프로젝트 설정 보기)")
            }
        }
    }

    // MARK: 프로젝트

    private var projectSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            header("프로젝트", "slider.horizontal.3", back: false)
            VStack(alignment: .leading, spacing: 6) {
                Text("화면 비율").font(.caption.bold())
                Picker("", selection: Binding(get: { model.project.aspect }, set: { v in model.edit { $0.aspect = v } })) {
                    ForEach(AspectRatio.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                let c = model.project.canvasSize
                Text("\(Int(c.width)) × \(Int(c.height))").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            Divider()
            backgroundSection
            Divider()
            autoZoomSection
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Label("전체 소리", systemImage: "speaker.wave.2").font(.subheadline.bold())
                Toggle("음소거", isOn: Binding(get: { model.project.muted }, set: { v in model.edit { $0.muted = v } }))
                slider("볼륨", value: Binding(get: { model.project.volume }, set: { v in model.editContinuously { $0.volume = v } }),
                       range: 0...2, format: { "\(Int($0 * 100))%" })
                    .disabled(model.project.muted)
            }
            Text("타임라인에서 클립·텍스트·오디오·확대를 누르면 여기서 자세히 바꿀 수 있어요.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var backgroundSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("배경", systemImage: "square.on.square").font(.subheadline.bold())
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 8), count: 6), spacing: 8) {
                swatch(selected: model.project.look.background == .none) {
                    ZStack { Color.black; Image(systemName: "nosign").font(.caption).foregroundStyle(.white.opacity(0.7)) }
                } action: { model.edit { $0.look.background = .none } }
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
                    .labelsHidden().frame(width: 30, height: 30).help("단색 배경")
            }
            slider("여백", value: lookBinding(\.padding), range: 0...0.25, format: { "\(Int($0 * 100))%" })
            slider("둥근 모서리", value: lookBinding(\.cornerRadius), range: 0...0.08, format: { "\(Int($0 * 1000) / 10)" })
            slider("그림자", value: lookBinding(\.shadow), range: 0...1, format: { "\(Int($0 * 100))%" })
        }
    }

    private var autoZoomSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("자동 확대", systemImage: "cursorarrow.click.2").font(.subheadline.bold())
            let autos = model.project.zooms.filter(\.isAuto).count
            if let cursor = model.recordingCursor, !cursor.clicks.isEmpty {
                Text("녹화 중 클릭 \(cursor.clicks.count)번 → 자동 확대 \(autos)개").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("녹화 클릭 기록이 없습니다. Z로 직접 넣을 수 있어요.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("다시 만들기") { model.regenerateAutoZooms() }
                    .disabled(model.recordingCursor?.clicks.isEmpty ?? true)
                Button("모두 지우기") { model.removeAutoZooms() }.disabled(autos == 0)
            }
            .controlSize(.small)
        }
    }

    // MARK: 클립

    private func clipSection(_ clip: Clip) -> some View {
        let asset = model.project.asset(clip.assetID)
        let isImage = asset?.kind == .image
        return VStack(alignment: .leading, spacing: 12) {
            header(isImage ? "이미지 클립" : "영상 클립", isImage ? "photo" : "film")
            Text(asset?.name ?? "없는 미디어").font(.caption).foregroundStyle(.secondary)
            if isImage {
                slider("보여 줄 길이", value: Binding(get: { clip.end - clip.start },
                                                 set: { v in model.editContinuously { $0.trimEnd(of: clip.id, to: clip.start + v) } }),
                       range: 0.5...30, format: { String(format: "%.1f초", $0) })
            } else {
                Picker("속도", selection: Binding(get: { clip.speed }, set: { v in model.edit { $0.setSpeed(v, for: clip.id) } })) {
                    ForEach([0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4, 8], id: \.self) { Text(String(format: "%g×", $0)).tag($0) }
                }
                Text("원본 \(timecode(clip.start)) – \(timecode(clip.end))").font(.caption2).foregroundStyle(.secondary)
                if asset?.hasAudio == true {
                    slider("클립 볼륨", value: clipBinding(clip.id, \.volume), range: 0...2, format: { "\(Int($0 * 100))%" })
                }
            }
            slider("페이드 인", value: clipBinding(clip.id, \.fadeIn), range: 0...3, format: { String(format: "%.1f초", $0) })
            slider("페이드 아웃", value: clipBinding(clip.id, \.fadeOut), range: 0...3, format: { String(format: "%.1f초", $0) })
            HStack {
                Button { model.splitAtPlayhead() } label: { Label("재생 위치에서 나누기", systemImage: "scissors") }
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label("삭제", systemImage: "trash") }
            }
            .controlSize(.small)
        }
    }

    // MARK: 텍스트

    private func textSection(_ id: UUID) -> some View {
        let text = model.project.texts.first { $0.id == id } ?? TextOverlay(text: "", at: 0)
        return VStack(alignment: .leading, spacing: 12) {
            header("텍스트", "textformat")
            TextField("내용", text: textBinding(id, \.text), axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.roundedBorder)
            Picker("서체", selection: Binding(get: { text.fontName ?? "" }, set: { v in
                let name: String? = v.isEmpty ? nil : v
                FontMemory.last = name
                model.edit { p in if let i = p.texts.firstIndex(where: { $0.id == id }) { p.texts[i].fontName = name } }
            })) {
                ForEach(FontChoice.available(including: text.fontName), id: \.title) { choice in
                    Text(choice.title).font(Font(choice.font(size: 13))).tag(choice.name ?? "")
                }
            }
            slider("크기", value: textBinding(id, \.size), range: 0.02...0.2, format: { "\(Int($0 * 1000) / 10)%" })
            HStack {
                Text("색").font(.caption)
                ColorPicker("", selection: Binding(get: { color(text.color) }, set: { c in
                    guard let rgba = RGBA(NSColor(c)) else { return }
                    model.editContinuously { p in if let i = p.texts.firstIndex(where: { $0.id == id }) { p.texts[i].color = rgba } }
                }), supportsOpacity: false).labelsHidden()
                Spacer()
                Toggle("뒤에 상자", isOn: textBinding(id, \.boxed)).toggleStyle(.checkbox)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("위치").font(.caption)
                HStack(alignment: .top, spacing: 12) {
                    positionGrid(id, current: text.position)
                    VStack(spacing: 4) {
                        slider("가로", value: positionBinding(id, x: true), range: 0...1, format: { "\(Int($0 * 100))%" })
                        slider("세로", value: positionBinding(id, x: false), range: 0...1, format: { "\(Int($0 * 100))%" })
                    }
                }
            }
            slider("시작", value: textBinding(id, \.at), range: 0...max(model.project.outputDuration, 1), format: { timecode($0) })
            slider("길이", value: textBinding(id, \.duration), range: 0.3...30, format: { String(format: "%.1f초", $0) })
            HStack {
                Button { model.seek(to: text.at + 0.05) } label: { Label("이 텍스트로 가기", systemImage: "arrow.right.to.line") }
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label("삭제", systemImage: "trash") }
            }
            .controlSize(.small)
        }
    }

    /// 9칸 위치 버튼 (위·가운데·아래 × 왼쪽·가운데·오른쪽)
    private func positionGrid(_ id: UUID, current: CGPoint) -> some View {
        let xs: [Double] = [0.2, 0.5, 0.8], ys: [Double] = [0.12, 0.5, 0.85]
        return Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(ys, id: \.self) { y in
                GridRow {
                    ForEach(xs, id: \.self) { x in
                        let on = abs(current.x - x) < 0.02 && abs(current.y - y) < 0.02
                        Button {
                            model.edit { p in if let i = p.texts.firstIndex(where: { $0.id == id }) { p.texts[i].position = CGPoint(x: x, y: y) } }
                        } label: {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(on ? Color.accentColor : Color.secondary.opacity(0.25))
                                .frame(width: 18, height: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: 오디오

    private func audioSection(_ clip: AudioClip) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header("오디오", "waveform")
            Text(model.project.asset(clip.assetID)?.name ?? "없는 미디어").font(.caption).foregroundStyle(.secondary)
            slider("볼륨", value: audioBinding(clip.id, \.volume), range: 0...2, format: { "\(Int($0 * 100))%" })
            slider("페이드 인", value: audioBinding(clip.id, \.fadeIn), range: 0...5, format: { String(format: "%.1f초", $0) })
            slider("페이드 아웃", value: audioBinding(clip.id, \.fadeOut), range: 0...5, format: { String(format: "%.1f초", $0) })
            Text("시작 \(timecode(clip.at)) · 길이 \(timecode(clip.duration))").font(.caption2).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label("삭제", systemImage: "trash") }
            }
            .controlSize(.small)
        }
    }

    // MARK: 확대

    private func zoomSection(_ id: UUID) -> some View {
        let zoom = model.project.zooms.first { $0.id == id } ?? ZoomSegment(start: 0, end: 1)
        let hasCursor = model.cursors[zoom.assetID]?.samples.isEmpty == false
        return VStack(alignment: .leading, spacing: 12) {
            header(zoom.isAuto ? "자동 확대" : "확대", "plus.magnifyingglass")
            slider("배율", value: zoomBinding(id, \.scale), range: 1.2...4, format: { String(format: "%.1f×", $0) })
            Toggle("커서 따라가기", isOn: zoomBinding(id, \.followsCursor)).disabled(!hasCursor)
            if !zoom.followsCursor || !hasCursor {
                slider("가로 위치", value: zoomCenterBinding(id, x: true), range: 0...1, format: { "\(Int($0 * 100))%" })
                slider("세로 위치", value: zoomCenterBinding(id, x: false), range: 0...1, format: { "\(Int($0 * 100))%" })
            }
            slider("길이", value: Binding(get: { zoom.end - zoom.start }, set: { v in
                model.editContinuously { p in
                    guard let i = p.zooms.firstIndex(where: { $0.id == id }) else { return }
                    p.zooms[i].end = p.zooms[i].start + v
                    p.zooms[i].isAuto = false
                }
            }), range: 0.5...15, format: { String(format: "%.1f초", $0) })
            HStack {
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label("삭제", systemImage: "trash") }
            }
            .controlSize(.small)
        }
    }

    // MARK: 모자이크

    private func blurSection(_ blur: BlurRegion) -> some View {
        let id = blur.id
        return VStack(alignment: .leading, spacing: 12) {
            header("가리기", "checkerboard.rectangle")
            Text("미리보기 화면에서 빨간 상자를 끌어 옮기고, 모서리를 끌어 크기를 바꿔요. 확대해도 가린 곳을 따라갑니다.")
                .font(.caption).foregroundStyle(.secondary)
            Picker("방식", selection: Binding(get: { blur.style }, set: { v in
                model.edit { p in if let i = p.blurs.firstIndex(where: { $0.id == id }) { p.blurs[i].style = v } }
            })) {
                Text("모자이크").tag(BlurRegion.Style.pixelate)
                Text("흐림").tag(BlurRegion.Style.blur)
            }
            .pickerStyle(.segmented)
            slider("세기", value: blurBinding(id, \.strength), range: 0...1, format: { "\(Int($0 * 100))%" })
            slider("시작", value: blurBinding(id, \.at), range: 0...max(model.project.outputDuration, 1), format: { timecode($0) })
            slider("길이", value: blurBinding(id, \.duration), range: 0.3...60, format: { String(format: "%.1f초", $0) })
            HStack {
                Button { model.seek(to: blur.at + 0.05) } label: { Label("이 구간으로 가기", systemImage: "arrow.right.to.line") }
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label("삭제", systemImage: "trash") }
            }
            .controlSize(.small)
        }
    }

    private func blurBinding(_ id: UUID, _ key: WritableKeyPath<BlurRegion, Double>) -> Binding<Double> {
        Binding(get: { model.project.blurs.first { $0.id == id }?[keyPath: key] ?? 0 },
                set: { v in model.editContinuously { p in if let i = p.blurs.firstIndex(where: { $0.id == id }) { p.blurs[i][keyPath: key] = v } } })
    }

    // MARK: 라이브러리 미디어

    private func assetSection(_ asset: MediaAsset) -> some View {
        let used = model.project.usageCount(of: asset.id)
        return VStack(alignment: .leading, spacing: 12) {
            header("미디어", asset.kind == .audio ? "music.note" : (asset.kind == .image ? "photo" : "film"))
            Text(asset.name).font(.callout.bold())
            Group {
                switch asset.kind {
                case .image: Text("이미지 · \(Int(asset.width)) × \(Int(asset.height))")
                case .video: Text("영상 · \(timecode(asset.duration)) · \(Int(asset.width)) × \(Int(asset.height))\(asset.hasAudio ? " · 소리 있음" : "")")
                case .audio: Text("오디오 · \(timecode(asset.duration))")
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            Text(used > 0 ? "타임라인에서 \(used)곳에 쓰는 중" : "타임라인에서 쓰지 않음").font(.caption2).foregroundStyle(.secondary)
            HStack {
                Button(asset.kind == .audio ? "오디오 트랙에 넣기" : "타임라인 끝에 넣기") { model.addToTimeline(asset.id) }
                Button("Finder에서 보기") { model.revealAsset(asset.id) }
            }
            .controlSize(.small)
            HStack {
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label("라이브러리에서 지우기  ⌫", systemImage: "trash") }
                    .controlSize(.small)
            }
        }
    }

    // MARK: 내보내기

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("", selection: $model.exportFormat) { ForEach(ExportFormat.allCases) { Text($0.title).tag($0) } }
                    .labelsHidden()
                Picker("", selection: $model.exportResolution) { ForEach(ExportResolution.allCases) { Text($0.title).tag($0) } }
                    .labelsHidden()
                    .frame(width: 84)
            }
            if let p = model.exportProgress {
                ProgressView(value: p) { Text("내보내는 중… \(Int(p * 100))%").font(.caption) }
            } else {
                Button { model.export() } label: {
                    Label("내보내기  ⌘E", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.project.clips.isEmpty && model.project.texts.isEmpty)
            }
            if let url = model.exportedURL {
                Button("Finder에서 보기: \(url.lastPathComponent)") { model.revealExport() }
                    .buttonStyle(.link).font(.caption)
            }
        }
    }

    // MARK: 도우미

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
            .controlSize(.small)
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
        Binding(get: { model.project.look[keyPath: key] }, set: { v in model.editContinuously { $0.look[keyPath: key] = v } })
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

    private func clipBinding(_ id: UUID, _ key: WritableKeyPath<Clip, Double>) -> Binding<Double> {
        Binding(get: { model.project.clips.first { $0.id == id }?[keyPath: key] ?? 0 },
                set: { v in model.editContinuously { p in if let i = p.clips.firstIndex(where: { $0.id == id }) { p.clips[i][keyPath: key] = v } } })
    }

    private func audioBinding(_ id: UUID, _ key: WritableKeyPath<AudioClip, Double>) -> Binding<Double> {
        Binding(get: { model.project.audioClips.first { $0.id == id }?[keyPath: key] ?? 0 },
                set: { v in model.editContinuously { p in if let i = p.audioClips.firstIndex(where: { $0.id == id }) { p.audioClips[i][keyPath: key] = v } } })
    }

    // 지운 직후에도 설정 패널이 한 번 더 읽을 수 있어서, 없으면 기본값을 돌려준다 (강제로 꺼내면 앱이 죽는다)
    private func textBinding<T>(_ id: UUID, _ key: WritableKeyPath<TextOverlay, T>) -> Binding<T> {
        Binding(get: { (model.project.texts.first { $0.id == id } ?? TextOverlay(text: "", at: 0))[keyPath: key] },
                set: { v in model.editContinuously { p in if let i = p.texts.firstIndex(where: { $0.id == id }) { p.texts[i][keyPath: key] = v } } })
    }

    private func positionBinding(_ id: UUID, x: Bool) -> Binding<Double> {
        Binding(
            get: { let p = model.project.texts.first { $0.id == id }?.position ?? .zero; return x ? p.x : p.y },
            set: { v in model.editContinuously { p in
                guard let i = p.texts.firstIndex(where: { $0.id == id }) else { return }
                if x { p.texts[i].position.x = v } else { p.texts[i].position.y = v }
            } }
        )
    }

    private func zoomBinding<T>(_ id: UUID, _ key: WritableKeyPath<ZoomSegment, T>) -> Binding<T> {
        Binding(
            get: { (model.project.zooms.first { $0.id == id } ?? ZoomSegment(start: 0, end: 1))[keyPath: key] },
            set: { v in model.editContinuously { p in
                if let i = p.zooms.firstIndex(where: { $0.id == id }) {
                    p.zooms[i][keyPath: key] = v
                    p.zooms[i].isAuto = false // 손댄 자동 확대는 직접 넣은 것으로 바뀐다
                }
            } }
        )
    }

    private func zoomCenterBinding(_ id: UUID, x: Bool) -> Binding<Double> {
        Binding(
            get: { let c = model.project.zooms.first { $0.id == id }?.center ?? CGPoint(x: 0.5, y: 0.5); return x ? c.x : c.y },
            set: { v in model.editContinuously { p in
                guard let i = p.zooms.firstIndex(where: { $0.id == id }) else { return }
                if x { p.zooms[i].center.x = v } else { p.zooms[i].center.y = v }
                p.zooms[i].isAuto = false
            } }
        )
    }
}
