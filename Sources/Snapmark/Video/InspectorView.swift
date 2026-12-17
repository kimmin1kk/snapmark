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
                    .help(L("선택 풀기 (프로젝트 설정 보기)", "Clear selection (show project settings)"))
            }
        }
    }

    // MARK: 프로젝트

    private var projectSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            header(L("프로젝트", "Project"), "slider.horizontal.3", back: false)
            VStack(alignment: .leading, spacing: 6) {
                Text(L("화면 비율", "Aspect ratio")).font(.caption.bold())
                Picker("", selection: Binding(get: { model.project.aspect }, set: { v in model.edit { $0.aspect = v } })) {
                    ForEach(AspectRatio.allCases) { Text($0.localizedTitle).tag($0) }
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
            clickEffectSection
            Divider()
            if model.project.assets.contains(where: { $0.cursorOverlay == true }) {
                cursorSection
                Divider()
            }
            if model.project.hasCamera {
                cameraSection
                Divider()
            }
            captionSection
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Label(L("전체 소리", "Master audio"), systemImage: "speaker.wave.2").font(.subheadline.bold())
                Toggle(L("음소거", "Mute"), isOn: Binding(get: { model.project.muted }, set: { v in model.edit { $0.muted = v } }))
                slider(L("볼륨", "Volume"), value: Binding(get: { model.project.volume }, set: { v in model.editContinuously { $0.volume = v } }),
                       range: 0...2, format: { "\(Int($0 * 100))%" })
                    .disabled(model.project.muted)
            }
            Text(L("타임라인에서 클립·텍스트·오디오·확대를 누르면 여기서 자세히 바꿀 수 있어요.", "Select a clip, text, audio or zoom on the timeline to edit it here."))
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var backgroundSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("배경", "Background"), systemImage: "square.on.square").font(.subheadline.bold())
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
                    .labelsHidden().frame(width: 30, height: 30).help(L("단색 배경", "Solid background"))
            }
            slider(L("여백", "Padding"), value: lookBinding(\.padding), range: 0...0.25, format: { "\(Int($0 * 100))%" })
            slider(L("둥근 모서리", "Corner radius"), value: lookBinding(\.cornerRadius), range: 0...0.08, format: { "\(Int($0 * 1000) / 10)" })
            slider(L("그림자", "Shadow"), value: lookBinding(\.shadow), range: 0...1, format: { "\(Int($0 * 100))%" })
        }
    }

    private var autoZoomSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L("자동 확대", "Auto zoom"), systemImage: "cursorarrow.click.2").font(.subheadline.bold())
            let autos = model.project.zooms.filter(\.isAuto).count
            if model.recordedClickCount > 0 {
                let clicks = model.recordedClickCount
                Text(L("녹화 중 클릭 \(clicks)번 → 자동 확대 \(autos)개", "\(clicks) clicks recorded → \(autos) auto zooms")).font(.caption).foregroundStyle(.secondary)
            } else {
                Text(L("녹화 클릭 기록이 없습니다. Z로 직접 넣을 수 있어요.", "No clicks were recorded. Press Z to add a zoom.")).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button(L("다시 만들기", "Rebuild")) { model.regenerateAutoZooms() }
                    .disabled(model.recordedClickCount == 0)
                Button(L("모두 지우기", "Remove all")) { model.removeAutoZooms() }.disabled(autos == 0)
            }
            .controlSize(.small)
        }
    }

    @State private var captionLanguage = SpeechCaptioner.language
    /// 저장한 스타일 목록이 바뀌면 다시 그리게 한다 (UserDefaults는 SwiftUI가 지켜보지 않는다)
    @State private var styleListVersion = 0
    /// 장면마다 켜고 끌 때 넘어가는 시간 (초)
    @State private var levelRamp = 1.0
    /// 내레이션에 맞출 때 소리 뒤에 남길 여유 (초)
    @State private var fitTail = 0.5

    private var captionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L("자동 자막", "Auto captions"), systemImage: "captions.bubble").font(.subheadline.bold())
            Picker(L("말하는 언어", "Spoken language"), selection: $captionLanguage) {
                ForEach(SpeechCaptioner.languages, id: \.id) { Text($0.name).tag($0.id) }
            }
            .onChange(of: captionLanguage) { _, v in SpeechCaptioner.language = v }
            HStack {
                Picker(L("모양", "Style"), selection: Binding(get: { model.project.captionStyle.id }, set: { id in
                    guard let style = CaptionStyles.all.first(where: { $0.id == id }) else { return }
                    model.edit { style.restyleAutoCaptions(in: &$0) }
                })) {
                    ForEach(CaptionStyles.all, id: \.id) { Text(CaptionStyles.title($0)).tag($0.id) }
                    if !CaptionStyles.all.contains(where: { $0.id == model.project.captionStyle.id }) {
                        Text(L("지운 스타일", "Deleted style")).tag(model.project.captionStyle.id)
                    }
                }
                if !CaptionStyles.custom.isEmpty {
                    Menu {
                        ForEach(CaptionStyles.custom, id: \.id) { style in
                            Button(L("\(style.name) 지우기", "Delete \(style.name)")) { CaptionStyles.delete(style); styleListVersion += 1 }
                        }
                    } label: { Image(systemName: "trash") }
                    .menuStyle(.borderlessButton).fixedSize()
                    .help(L("내가 저장한 스타일 지우기", "Delete a saved style"))
                }
            }
            .id(styleListVersion)
            let autos = model.project.texts.filter(\.isAutoCaption).count
            HStack {
                Button(autos > 0 ? L("다시 만들기", "Redo") : L("말로 자막 만들기", "Make captions")) { model.generateCaptions() }
                    .disabled(model.captionStatus != nil)
                Button(L("모두 지우기", "Remove all")) { model.removeAutoCaptions() }.disabled(autos == 0 || model.captionStatus != nil)
            }
            .controlSize(.small)
            if let status = model.captionStatus {
                HStack(spacing: 6) { ProgressView().controlSize(.small); Text(status).font(.caption) }
            } else {
                Text(autos > 0 ? L("자동 자막 \(autos)개. 텍스트처럼 고치고 옮길 수 있어요.", "\(autos) captions. Edit and move them like any text.")
                               : L("이 맥에서 받아씁니다. 마이크를 따로 녹음했으면 마이크 소리를 씁니다.", "Transcribed on this Mac. Uses the separate mic track when there is one."))
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private var cursorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L("커서", "Cursor"), systemImage: "cursorarrow").font(.subheadline.bold())
            Toggle(L("커서 보이기", "Show cursor"),
                   isOn: Binding(get: { model.project.cursor.visible }, set: { v in model.edit { $0.cursor.visible = v } }))
            slider(L("크기", "Size"), value: Binding(get: { model.project.cursor.size }, set: { v in model.editContinuously { $0.cursor.size = v } }),
                   range: CursorStyle.sizeRange, format: { String(format: "%.1f×", $0) })
                .disabled(!model.project.cursor.visible)
            slider(L("부드럽게", "Smoothing"), value: Binding(get: { model.project.cursor.smoothing }, set: { v in model.editContinuously { $0.cursor.smoothing = v } }),
                   range: 0...1, format: { "\(Int($0 * 100))%" })
                .disabled(!model.project.cursor.visible)
            Text(L("커서를 따로 기록한 녹화에서만 다시 그립니다. 모양은 늘 화살표입니다.", "Redrawn only for recordings that recorded the cursor separately. Always drawn as an arrow."))
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    /// 같이 찍은 카메라를 얹는 작은 창
    private var cameraSection: some View {
        let cam = model.project.camera
        let canvas = model.project.canvasSize
        return VStack(alignment: .leading, spacing: 8) {
            Label(L("카메라", "Camera"), systemImage: "person.crop.circle").font(.subheadline.bold())
            Toggle(L("카메라 창 보이기", "Show camera"), isOn: Binding(get: { cam.visible }, set: { v in model.edit { $0.camera.visible = v } }))
            Group {
                Picker(L("모양", "Shape"), selection: Binding(get: { cam.shape }, set: { v in model.edit { $0.camera.shape = v } })) {
                    Text(L("원", "Circle")).tag(CameraOverlay.Shape.circle)
                    Text(L("둥근 사각형", "Rounded")).tag(CameraOverlay.Shape.rounded)
                }
                .pickerStyle(.segmented)
                slider(L("크기", "Size"), value: Binding(get: { cam.size }, set: { v in model.editContinuously { $0.camera.size = v } }),
                       range: CameraOverlay.sizeRange, format: { "\(Int(($0 * 100).rounded()))%" })
                HStack(spacing: 6) {
                    Text(L("자리", "Place")).font(.caption)
                    ForEach([(L("↖", "↖"), false, false), (L("↗", "↗"), true, false), (L("↙", "↙"), false, true), (L("↘", "↘"), true, true)], id: \.0) { title, right, bottom in
                        Button(title) {
                            model.edit { $0.camera.position = CameraOverlay.corner(right: right, bottom: bottom, size: cam.size, shape: cam.shape, canvas: canvas) }
                        }
                    }
                }
                .controlSize(.small)
                slider(L("가로", "Horizontal"), value: Binding(get: { cam.position.x }, set: { v in model.editContinuously { $0.camera.position.x = v } }),
                       range: 0...1, format: { "\(Int($0 * 100))%" })
                slider(L("세로", "Vertical"), value: Binding(get: { cam.position.y }, set: { v in model.editContinuously { $0.camera.position.y = v } }),
                       range: 0...1, format: { "\(Int($0 * 100))%" })
                Toggle(L("거울처럼 뒤집기", "Mirror"), isOn: Binding(get: { cam.mirrored }, set: { v in model.edit { $0.camera.mirrored = v } }))
            }
            .disabled(!cam.visible)
        }
    }

    private var clickEffectSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L("클릭 표시", "Click highlight"), systemImage: "hand.tap").font(.subheadline.bold())
            HStack {
                Toggle(L("클릭한 곳에 파동", "Ripple where you clicked"),
                       isOn: Binding(get: { model.project.clickEffect.enabled }, set: { v in model.edit { $0.clickEffect.enabled = v } }))
                Spacer()
                ColorPicker("", selection: Binding(
                    get: { color(model.project.clickEffect.color) },
                    set: { c in if let rgba = RGBA(NSColor(c)) { model.editContinuously { $0.clickEffect.color = rgba } } }
                ), supportsOpacity: false)
                .labelsHidden()
                .disabled(!model.project.clickEffect.enabled)
            }
            slider(L("크기", "Size"), value: Binding(get: { model.project.clickEffect.size },
                                                     set: { v in model.editContinuously { $0.clickEffect.size = v } }),
                   range: ClickEffect.sizeRange, format: { "\(Int($0 * 1000) / 10)%" })
                .disabled(!model.project.clickEffect.enabled)
            if model.recordedClickCount == 0 {
                Text(L("녹화 클릭 기록이 있는 영상에만 보입니다.", "Shows only on recordings with recorded clicks.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 클립

    private func clipSection(_ clip: Clip) -> some View {
        let asset = model.project.asset(clip.assetID)
        let isImage = asset?.kind == .image
        return VStack(alignment: .leading, spacing: 12) {
            header(isImage ? L("이미지 클립", "Image clip") : L("영상 클립", "Video clip"), isImage ? "photo" : "film")
            Text(asset?.name ?? L("없는 미디어", "Missing media")).font(.caption).foregroundStyle(.secondary)
            if isImage {
                slider(L("보여 줄 길이", "Duration"), value: Binding(get: { clip.end - clip.start },
                                                 set: { v in model.editContinuously { $0.trimEnd(of: clip.id, to: clip.start + v) } }),
                       range: 0.5...30, format: { String(format: L("%.1f초", "%.1fs"), $0) })
            } else {
                Picker(L("속도", "Speed"), selection: Binding(get: { clip.speed }, set: { v in model.edit { $0.setSpeed(v, for: clip.id) } })) {
                    ForEach([0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4, 8], id: \.self) { Text(String(format: "%g×", $0)).tag($0) }
                }
                Text(L("원본 \(timecode(clip.start)) – \(timecode(clip.end))", "Source \(timecode(clip.start)) – \(timecode(clip.end))")).font(.caption2).foregroundStyle(.secondary)
                let hasMic = asset?.micPath != nil
                if asset?.hasAudio == true {
                    // 마이크를 따로 녹음한 녹화면 영상 파일의 소리는 시스템 소리
                    slider(hasMic ? L("시스템 소리", "System audio") : L("클립 볼륨", "Clip volume"),
                           value: clipBinding(clip.id, \.volume), range: 0...2, format: { "\(Int($0 * 100))%" })
                }
                if hasMic {
                    slider(L("마이크", "Microphone"), value: clipBinding(clip.id, \.micVolume), range: 0...2, format: { "\(Int($0 * 100))%" })
                }
            }
            slider(L("페이드 인", "Fade in"), value: clipBinding(clip.id, \.fadeIn), range: 0...3, format: { String(format: L("%.1f초", "%.1fs"), $0) })
            slider(L("페이드 아웃", "Fade out"), value: clipBinding(clip.id, \.fadeOut), range: 0...3, format: { String(format: L("%.1f초", "%.1fs"), $0) })
            if let i = model.project.clips.firstIndex(where: { $0.id == clip.id }), i > 0 {
                slider(L("앞 클립에서 넘어오기", "Crossfade from previous"), value: clipBinding(clip.id, \.transition),
                       range: 0...Clip.maxTransition, format: { $0 < 0.05 ? L("없음", "Off") : String(format: L("%.1f초", "%.1fs"), $0) })
                if clip.transition > 0.05, model.project.effectiveTransition(at: i) + 0.01 < clip.transition {
                    Text(L("클립이 짧아 \(String(format: "%.1f", model.project.effectiveTransition(at: i)))초만 겹칩니다.",
                           "Clips are short, so only \(String(format: "%.1f", model.project.effectiveTransition(at: i)))s overlap."))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            HStack {
                Button { model.splitAtPlayhead() } label: { Label(L("재생 위치에서 나누기", "Split at playhead"), systemImage: "scissors") }
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label(L("삭제", "Delete"), systemImage: "trash") }
            }
            .controlSize(.small)
        }
    }

    // MARK: 텍스트

    private func textSection(_ id: UUID) -> some View {
        let text = model.project.texts.first { $0.id == id } ?? TextOverlay(text: "", at: 0)
        return VStack(alignment: .leading, spacing: 12) {
            header(L("텍스트", "Text"), "textformat")
            TextField(L("내용", "Text"), text: textBinding(id, \.text), axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.roundedBorder)
            Picker(L("서체", "Font"), selection: Binding(get: { text.fontName ?? "" }, set: { v in
                let name: String? = v.isEmpty ? nil : v
                FontMemory.last = name
                model.edit { p in if let i = p.texts.firstIndex(where: { $0.id == id }) { p.texts[i].fontName = name } }
            })) {
                ForEach(FontChoice.available(including: text.fontName), id: \.title) { choice in
                    Text(choice.title).font(Font(choice.font(size: 13))).tag(choice.name ?? "")
                }
            }
            slider(L("크기", "Size"), value: textBinding(id, \.size), range: 0.02...0.2, format: { "\(Int($0 * 1000) / 10)%" })
            HStack {
                Text(L("색", "Color")).font(.caption)
                ColorPicker("", selection: Binding(get: { color(text.color) }, set: { c in
                    guard let rgba = RGBA(NSColor(c)) else { return }
                    model.editContinuously { p in if let i = p.texts.firstIndex(where: { $0.id == id }) { p.texts[i].color = rgba } }
                }), supportsOpacity: false).labelsHidden()
                Spacer()
                Toggle(L("상자", "Box"), isOn: textBinding(id, \.boxed)).toggleStyle(.checkbox)
                Toggle(L("테두리", "Outline"), isOn: textBinding(id, \.outline)).toggleStyle(.checkbox)
            }
            if text.boxed {
                slider(L("상자 진하기", "Box opacity"), value: Binding(get: { text.boxOpacity ?? TextOverlay.defaultBoxOpacity }, set: { v in
                    model.editContinuously { p in if let i = p.texts.firstIndex(where: { $0.id == id }) { p.texts[i].boxOpacity = v } }
                }), range: 0.1...1, format: { "\(Int(($0 * 100).rounded()))%" })
            }
            HStack {
                Menu(L("스타일 입히기", "Apply style")) {
                    ForEach(CaptionStyles.all, id: \.id) { style in
                        Button(CaptionStyles.title(style)) {
                            model.edit { p in if let i = p.texts.firstIndex(where: { $0.id == id }) { style.apply(to: &p.texts[i], position: false) } }
                        }
                    }
                }
                .fixedSize()
                Menu(L("저장", "Save")) {
                    Button(L("이 모양을 스타일로 저장", "Save this look as a style")) {
                        CaptionStyles.save(from: text); styleListVersion += 1
                    }
                    Button(L("저장하고 모든 자동 자막에 쓰기", "Save and use for all auto captions")) {
                        let style = CaptionStyles.save(from: text); styleListVersion += 1
                        model.edit { style.restyleAutoCaptions(in: &$0) }
                    }
                }
                .fixedSize()
            }
            .controlSize(.small)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("위치: 미리보기에서 글자를 끌어 옮기세요 (가운데에 붙어요)", "Position: drag the text on the preview (it snaps to the center)")).font(.caption).foregroundStyle(.secondary)
                slider(L("가로", "Horizontal"), value: positionBinding(id, x: true), range: 0...1, format: { "\(Int($0 * 100))%" })
                slider(L("세로", "Vertical"), value: positionBinding(id, x: false), range: 0...1, format: { "\(Int($0 * 100))%" })
            }
            slider(L("시작", "Start"), value: textBinding(id, \.at), range: 0...max(model.project.outputDuration, 1), format: { timecode($0) })
            slider(L("길이", "Length"), value: textBinding(id, \.duration), range: 0.3...30, format: { String(format: L("%.1f초", "%.1fs"), $0) })
            HStack {
                Button { model.seek(to: text.at + 0.05) } label: { Label(L("이 텍스트로 가기", "Go to this text"), systemImage: "arrow.right.to.line") }
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label(L("삭제", "Delete"), systemImage: "trash") }
            }
            .controlSize(.small)
        }
    }

    // MARK: 오디오

    private func audioSection(_ clip: AudioClip) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header(L("오디오", "Audio"), "waveform")
            Text(model.project.asset(clip.assetID)?.name ?? L("없는 미디어", "Missing media")).font(.caption).foregroundStyle(.secondary)
            slider(L("볼륨", "Volume"), value: audioBinding(clip.id, \.volume), range: 0...2, format: { "\(Int($0 * 100))%" })
            slider(L("페이드 인", "Fade in"), value: audioBinding(clip.id, \.fadeIn), range: 0...5, format: { String(format: L("%.1f초", "%.1fs"), $0) })
            slider(L("페이드 아웃", "Fade out"), value: audioBinding(clip.id, \.fadeOut), range: 0...5, format: { String(format: L("%.1f초", "%.1fs"), $0) })
            Text(L("시작 \(timecode(clip.at)) · 길이 \(timecode(clip.duration))", "Starts \(timecode(clip.at)) · length \(timecode(clip.duration))")).font(.caption2).foregroundStyle(.secondary)
            Toggle(L("되풀이", "Loop"), isOn: Binding(get: { clip.loopLength != nil }, set: { on in model.edit { $0.setAudioLoop(clip.id, on) } }))
                .toggleStyle(.checkbox)
            if clip.loopLength != nil {
                Text(L("영상 끝까지 되풀이합니다. 타임라인에서 오른쪽 끝을 끌어 길이를 바꿔요.", "Repeats to the end of the video. Drag its right edge on the timeline to change the length."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            audioLevelSection(clip)
            narrationFitSection(clip)
            HStack {
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label(L("삭제", "Delete"), systemImage: "trash") }
            }
            .controlSize(.small)
        }
    }

    /// 내레이션에 맞추기: 이 소리가 덮는 장면의 클립 속도를 같은 비율로 바꿔 소리 끝 + 여유에 끝나게 한다
    private func narrationFitSection(_ clip: AudioClip) -> some View {
        var preview = model.project
        let fit = clip.loopLength == nil ? preview.fitScene(toNarration: clip.id, tail: fitTail) : nil
        return VStack(alignment: .leading, spacing: 6) {
            Text(L("영상을 이 내레이션에 맞추기", "Fit the video to this narration")).font(.caption.weight(.semibold))
            if let fit {
                let count = fit.clips.count
                Text(L("클립 \(count)개(다음 내레이션 앞까지)의 속도를 같은 비율로 바꿉니다. \(timecode(fit.oldLength)) → \(timecode(fit.newLength))",
                       "Changes the speed of \(count) clips (up to the next narration) by the same ratio. \(timecode(fit.oldLength)) → \(timecode(fit.newLength))"))
                    .font(.caption).foregroundStyle(.secondary)
                if fit.limited {
                    Text(L("0.25×–8× 안에서는 다 맞출 수 없어 가장 가까운 길이로 맞춥니다.", "It can't fit within 0.25×–8×, so it gets as close as it can."))
                        .font(.caption).foregroundStyle(.orange)
                }
                slider(L("끝 여유", "Tail"), value: $fitTail, range: 0...3, format: { String(format: L("%.1f초", "%.1fs"), $0) })
                Button(L("맞추기", "Fit")) { model.edit { $0.fitScene(toNarration: clip.id, tail: fitTail) } }
                    .controlSize(.small)
                    .disabled(abs(fit.newLength - fit.oldLength) < 0.01)
            } else {
                Text(clip.loopLength != nil
                     ? L("되풀이하는 음악에는 쓸 수 없습니다.", "Not for looping music.")
                     : L("영상 트랙에 클립이 있어야 합니다.", "Needs clips on the video track."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// 장면마다 켜고 끄기: 재생 위치에서 볼륨 배율을 바꾸고 다음 변화까지 둔다
    private func audioLevelSection(_ clip: AudioClip) -> some View {
        let id = clip.id
        let local = model.playhead - clip.at
        let inside = local >= 0 && local <= clip.duration
        return VStack(alignment: .leading, spacing: 6) {
            Text(L("장면마다 켜고 끄기", "Switch on and off by scene")).font(.caption.weight(.semibold))
            Text(inside
                 ? L("재생 위치부터 서서히 바뀌고, 다음 변화까지 그대로입니다.", "Changes gradually from the playhead and holds until the next change.")
                 : L("재생 위치를 이 클립 위로 옮기세요.", "Move the playhead over this clip."))
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                ForEach([(L("켜기", "On"), 1.0), (L("반", "Half"), 0.5), (L("끄기", "Off"), 0.0)], id: \.1) { title, v in
                    Button(title) { model.edit { $0.setAudioLevel(id, atOutput: model.playhead, to: v, ramp: levelRamp) } }
                }
            }
            .controlSize(.small)
            .disabled(!inside)
            slider(L("넘어가는 시간", "Ramp"), value: $levelRamp, range: 0...5, format: { String(format: L("%.1f초", "%.1fs"), $0) })
            ForEach(Array(clip.levels.enumerated()), id: \.offset) { i, level in
                HStack(spacing: 6) {
                    Button(timecode(clip.at + level.t)) { model.seek(to: clip.at + level.t) }
                        .buttonStyle(.borderless).font(.caption.monospacedDigit())
                    Slider(value: Binding(get: { level.volume }, set: { v in
                        model.editContinuously { p in
                            if let k = p.audioClips.firstIndex(where: { $0.id == id }), i < p.audioClips[k].levels.count { p.audioClips[k].levels[i].volume = v }
                        }
                    }), in: 0...1)
                    Text("\(Int((level.volume * 100).rounded()))%").font(.caption2.monospacedDigit()).frame(width: 34, alignment: .trailing)
                    Button { model.edit { p in
                        if let k = p.audioClips.firstIndex(where: { $0.id == id }), i < p.audioClips[k].levels.count { p.audioClips[k].levels.remove(at: i) }
                    } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                }
            }
        }
    }

    // MARK: 확대

    private func zoomSection(_ id: UUID) -> some View {
        let zoom = model.project.zooms.first { $0.id == id } ?? ZoomSegment(start: 0, end: 1)
        let hasCursor = model.cursors[zoom.assetID]?.samples.isEmpty == false
        return VStack(alignment: .leading, spacing: 12) {
            header(zoom.isAuto ? L("자동 확대", "Auto zoom") : L("확대", "Zoom"), "plus.magnifyingglass")
            slider(L("배율", "Scale"), value: zoomBinding(id, \.scale), range: 1.2...4, format: { String(format: "%.1f×", $0) })
            Toggle(L("커서 따라가기", "Follow cursor"), isOn: zoomBinding(id, \.followsCursor)).disabled(!hasCursor)
            if !zoom.followsCursor || !hasCursor {
                slider(L("가로 위치", "Horizontal position"), value: zoomCenterBinding(id, x: true), range: 0...1, format: { "\(Int($0 * 100))%" })
                slider(L("세로 위치", "Vertical position"), value: zoomCenterBinding(id, x: false), range: 0...1, format: { "\(Int($0 * 100))%" })
            }
            slider(L("길이", "Length"), value: Binding(get: { zoom.end - zoom.start }, set: { v in
                model.editContinuously { p in
                    guard let i = p.zooms.firstIndex(where: { $0.id == id }) else { return }
                    p.zooms[i].end = p.zooms[i].start + v
                    p.zooms[i].isAuto = false
                }
            }), range: 0.5...15, format: { String(format: L("%.1f초", "%.1fs"), $0) })
            HStack {
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label(L("삭제", "Delete"), systemImage: "trash") }
            }
            .controlSize(.small)
        }
    }

    // MARK: 모자이크

    private func blurSection(_ blur: BlurRegion) -> some View {
        let id = blur.id
        return VStack(alignment: .leading, spacing: 12) {
            header(L("가리기", "Hide"), "checkerboard.rectangle")
            Text(L("미리보기 화면에서 빨간 상자를 끌어 옮기고, 모서리를 끌어 크기를 바꿔요. 확대해도 가린 곳을 따라갑니다.", "Drag the red box on the preview to move it, and its corners to resize. It stays on the content through zooms."))
                .font(.caption).foregroundStyle(.secondary)
            Picker(L("방식", "Style"), selection: Binding(get: { blur.style }, set: { v in
                model.edit { p in if let i = p.blurs.firstIndex(where: { $0.id == id }) { p.blurs[i].style = v } }
            })) {
                Text(L("모자이크", "Mosaic")).tag(BlurRegion.Style.pixelate)
                Text(L("흐림", "Blur")).tag(BlurRegion.Style.blur)
            }
            .pickerStyle(.segmented)
            slider(L("세기", "Strength"), value: blurBinding(id, \.strength), range: 0...1, format: { "\(Int($0 * 100))%" })
            slider(L("시작", "Start"), value: blurBinding(id, \.at), range: 0...max(model.project.outputDuration, 1), format: { timecode($0) })
            slider(L("길이", "Length"), value: blurBinding(id, \.duration), range: 0.3...60, format: { String(format: L("%.1f초", "%.1fs"), $0) })
            HStack {
                Button { model.seek(to: blur.at + 0.05) } label: { Label(L("이 구간으로 가기", "Go to this region"), systemImage: "arrow.right.to.line") }
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label(L("삭제", "Delete"), systemImage: "trash") }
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
            header(L("미디어", "Media"), asset.kind == .audio ? "music.note" : (asset.kind == .image ? "photo" : "film"))
            Text(asset.name).font(.callout.bold())
            Group {
                switch asset.kind {
                case .image: Text(L("이미지 · \(Int(asset.width)) × \(Int(asset.height))", "Image · \(Int(asset.width)) × \(Int(asset.height))"))
                case .video:
                    let sound = asset.hasAudio ? L(" · 소리 있음", " · with sound") : ""
                    Text(L("영상", "Video") + " · \(timecode(asset.duration)) · \(Int(asset.width)) × \(Int(asset.height))" + sound)
                case .audio: Text(L("오디오 · \(timecode(asset.duration))", "Audio · \(timecode(asset.duration))"))
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            Text(used > 0 ? L("타임라인에서 \(used)곳에 쓰는 중", "Used in \(used) places on the timeline") : L("타임라인에서 쓰지 않음", "Not on the timeline")).font(.caption2).foregroundStyle(.secondary)
            HStack {
                Button(asset.kind == .audio ? L("오디오 트랙에 넣기", "Add to audio track") : L("타임라인 끝에 넣기", "Add to end of timeline")) { model.addToTimeline(asset.id) }
                Button(L("Finder에서 보기", "Show in Finder")) { model.revealAsset(asset.id) }
            }
            .controlSize(.small)
            HStack {
                Spacer()
                Button(role: .destructive) { model.deleteSelection() } label: { Label(L("라이브러리에서 지우기  ⌫", "Remove from library  ⌫"), systemImage: "trash") }
                    .controlSize(.small)
            }
        }
    }

    // MARK: 내보내기

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(L("용도", "For"), selection: Binding(
                get: { ExportPreset.matching(format: model.exportFormat, resolution: model.exportResolution, aspect: model.project.aspect)?.rawValue ?? "" },
                set: { v in
                    guard let preset = ExportPreset(rawValue: v) else { return }
                    model.exportFormat = preset.format
                    model.exportResolution = preset.resolution
                    if let aspect = preset.aspect, aspect != model.project.aspect { model.edit { $0.aspect = aspect } }
                })) {
                Text(L("직접 고르기", "Custom")).tag("")
                ForEach(ExportPreset.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .help(L("유튜브·쇼츠는 화면 비율도 맞춥니다 (실행 취소 가능)", "YouTube and Shorts also set the aspect ratio (undoable)"))
            HStack {
                Picker("", selection: $model.exportFormat) { ForEach(ExportFormat.allCases) { Text($0.title).tag($0) } }
                    .labelsHidden()
                Picker("", selection: $model.exportResolution) { ForEach(ExportResolution.allCases) { Text($0.title).tag($0) } }
                    .labelsHidden()
                    .frame(width: 84)
            }
            if let p = model.exportProgress {
                ProgressView(value: p) { Text(L("내보내는 중… \(Int(p * 100))%", "Exporting… \(Int(p * 100))%")).font(.caption) }
            } else {
                Button { model.export() } label: {
                    Label(L("내보내기  ⌘E", "Export  ⌘E"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.project.clips.isEmpty && model.project.texts.isEmpty)
            }
            if let url = model.exportedURL {
                HStack(spacing: 6) {
                    // 카카오톡, 메시지, AirDrop, 메일 등 macOS 공유 메뉴
                    ShareLink(item: url) { Label(L("공유…", "Share…"), systemImage: "square.and.arrow.up") }
                    Button { model.copyExport() } label: { Label(L("파일 복사", "Copy File"), systemImage: "doc.on.doc") }
                        .help(L("채팅 창에 붙여 넣으면 영상 파일로 보내집니다", "Paste into a chat to send the video file"))
                }
                .controlSize(.small)
                Button(L("Finder에서 보기: \(url.lastPathComponent)", "Show in Finder: \(url.lastPathComponent)")) { model.revealExport() }
                    .buttonStyle(.link).font(.caption)
            }
            if let status = model.handoffStatus {
                HStack(spacing: 6) { ProgressView().controlSize(.small); Text(status).font(.caption) }
            } else {
                Button(L("다른 편집 툴로 내보내기…", "Export for Other Editors…")) { model.exportHandoff() }
                    .buttonStyle(.link).font(.caption)
                    .disabled(model.project.clips.isEmpty || model.exportProgress != nil)
                    .help(L("Final Cut, Premiere, DaVinci에서 이어서 편집할 수 있게 클립별 파일과 타임라인(FCPXML, XML), 텍스트(SRT)를 만듭니다. 모자이크는 구워 넣습니다.",
                            "Writes one file per clip plus a timeline (FCPXML, XML) and texts (SRT) to keep editing in Final Cut, Premiere or DaVinci. Mosaics are burned in."))
                Button(L("단계 가이드 내보내기…", "Export Step Guide…")) { model.exportStepGuide() }
                    .buttonStyle(.link).font(.caption)
                    .disabled(model.recordedClickCount == 0 || model.exportProgress != nil)
                    .help(L("녹화 중 클릭마다 그 순간 화면에 누른 곳을 표시하고 설명 초안을 붙여 PDF와 Markdown으로 만듭니다. 사용 설명서나 업무 매뉴얼에 씁니다.",
                            "Makes a PDF and Markdown guide with one marked screenshot and a draft caption per recorded click, for manuals and how-tos."))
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
