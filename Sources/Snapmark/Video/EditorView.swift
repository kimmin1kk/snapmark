import AVKit
import SnapmarkCore
import SwiftUI

// MARK: - 전체 배치: 라이브러리 | 미리보기 + 타임라인 | 설정

@available(macOS 26.0, *)
struct EditorView: View {
    @Bindable var model: EditorModel
    @AppStorage("editor.showShortcuts") private var showShortcuts = true
    /// 언어를 바꾸면 화면 전체를 다시 그려 문구를 바꾼다
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system.rawValue

    var body: some View {
        HStack(spacing: 0) {
            LibraryView(model: model)
                .frame(width: 236)
            Divider()
            VStack(spacing: 0) {
                PlayerView(player: model.player)
                    .background(Color(white: 0.12))
                    .overlay { TextOverlayEditor(model: model) }
                    .overlay { BlurRegionEditor(model: model) }
                TransportBar(model: model)
                if showShortcuts { ShortcutHints() }
                Divider()
                TimelineView(model: model)
                    .frame(height: 250)
            }
            Divider()
            InspectorView(model: model)
                .frame(width: 300)
        }
        .frame(minWidth: 1180, minHeight: 700)
        .id(language)
        .alert(L("문제가 생겼습니다", "Something went wrong"), isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button(L("확인", "OK")) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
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
        // 영상 속 글자 인식(라이브 텍스트) 버튼이 미리보기 위에 떠서 편집을 가리므로 끈다
        v.allowsVideoFrameAnalysis = false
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
    @AppStorage("editor.showShortcuts") private var showShortcuts = true

    var body: some View {
        HStack(spacing: 4) {
            HoverButton(title: nil, icon: "backward.end.fill", tip: L("처음으로", "Go to start"), shortcut: "Home") { model.seek(to: 0) }
            HoverButton(title: nil, icon: model.isPlaying ? "pause.fill" : "play.fill",
                        tip: model.isPlaying ? L("일시 정지", "Pause") : L("재생", "Play"), shortcut: "Space") { model.togglePlay() }

            Text("\(timecode(model.playhead)) / \(timecode(model.project.outputDuration))")
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)

            Spacer()

            HoverButton(title: L("나누기", "Split"), icon: "scissors", tip: L("재생 위치에서 클립 나누기", "Split the clip at the playhead"), shortcut: "S") { model.splitAtPlayhead() }
            HoverButton(title: L("텍스트", "Text"), icon: "textformat", tip: L("재생 위치에 텍스트 넣기", "Add text at the playhead"), shortcut: "T") { model.addTextAtPlayhead() }
            HoverButton(title: L("확대", "Zoom"), icon: "plus.magnifyingglass", tip: L("재생 위치에 확대 넣기", "Add a zoom at the playhead"), shortcut: "Z") { model.addZoomAtPlayhead() }
            HoverButton(title: L("모자이크", "Mosaic"), icon: "checkerboard.rectangle", tip: L("재생 위치에 모자이크 넣기", "Add a mosaic at the playhead"), shortcut: "M") { model.addBlurAtPlayhead() }
            HoverButton(title: L("삭제", "Delete"), icon: "trash", tip: L("고른 것 지우기", "Delete the selection"), shortcut: "⌫", disabled: model.selection == nil) { model.deleteSelection() }
            Divider().frame(height: 18).padding(.horizontal, 4)
            HoverButton(title: nil, icon: "arrow.uturn.backward", tip: L("실행 취소", "Undo"), shortcut: "⌘Z") { model.undo() }
            HoverButton(title: nil, icon: "arrow.uturn.forward", tip: L("다시 실행", "Redo"), shortcut: "⇧⌘Z") { model.redo() }
            Divider().frame(height: 18).padding(.horizontal, 4)
            HoverButton(title: nil, icon: showShortcuts ? "keyboard.fill" : "keyboard",
                        tip: showShortcuts ? L("단축키 안내 숨기기", "Hide shortcut hints") : L("단축키 안내 보이기", "Show shortcut hints")) { showShortcuts.toggle() }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

func timecode(_ t: Double) -> String {
    let t = max(0, t.isFinite ? t : 0)
    let m = Int(t) / 60, s = Int(t) % 60, d = Int((t - floor(t)) * 10)
    return String(format: "%d:%02d.%d", m, s, d)
}

/// 라이브러리 → 타임라인 끌어다 놓기에 쓰는 주소 (Finder 파일과 같은 URL 형식으로 다룬다)
enum AssetDrag {
    static let scheme = "snapmark-asset"
    static func url(_ id: UUID) -> URL { URL(string: "\(scheme)://\(id.uuidString)")! }
    static func id(from url: URL) -> UUID? {
        guard url.scheme == scheme, let host = url.host() else { return nil }
        return UUID(uuidString: host)
    }
}
