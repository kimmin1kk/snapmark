import AVKit
import SnapmarkCore
import SwiftUI

// MARK: - 전체 배치: 라이브러리 | 미리보기 + 타임라인 | 설정

@available(macOS 26.0, *)
struct EditorView: View {
    @Bindable var model: EditorModel

    var body: some View {
        HStack(spacing: 0) {
            LibraryView(model: model)
                .frame(width: 236)
            Divider()
            VStack(spacing: 0) {
                PlayerView(player: model.player)
                    .background(Color(white: 0.12))
                TransportBar(model: model)
                Divider()
                TimelineView(model: model)
                    .frame(height: 250)
            }
            Divider()
            InspectorView(model: model)
                .frame(width: 300)
        }
        .frame(minWidth: 1180, minHeight: 700)
        .alert("문제가 생겼습니다", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("확인") { model.errorMessage = nil }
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
        HStack(spacing: 12) {
            Button { model.seek(to: 0) } label: { Image(systemName: "backward.end.fill") }
                .help("처음으로  Home")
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
            Button { model.addTextAtPlayhead() } label: { Label("텍스트", systemImage: "textformat") }
                .help("재생 위치에 텍스트 넣기  T")
            Button { model.addZoomAtPlayhead() } label: { Label("확대", systemImage: "plus.magnifyingglass") }
                .help("재생 위치에 확대 넣기  Z")
            Button { model.deleteSelection() } label: { Label("삭제", systemImage: "trash") }
                .help("고른 것 지우기  ⌫")
                .disabled(model.selection == nil)
            Divider().frame(height: 18)
            Button { model.undo() } label: { Image(systemName: "arrow.uturn.backward") }.help("실행 취소  ⌘Z")
            Button { model.redo() } label: { Image(systemName: "arrow.uturn.forward") }.help("다시 실행  ⇧⌘Z")
        }
        .buttonStyle(.borderless)
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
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
