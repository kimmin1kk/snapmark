import SnapmarkCore
import SwiftUI

/// 미디어 라이브러리: 녹화와 가져온 영상·이미지·오디오. 끌어다 타임라인에 놓거나 두 번 눌러 맨 끝에 넣는다
@available(macOS 26.0, *)
struct LibraryView: View {
    @Bindable var model: EditorModel
    @State private var dropTargeted = false
    @State private var hoveredAsset: UUID?

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L("미디어", "Media")).font(.headline)
                Spacer()
                Button { model.chooseFilesToImport() } label: { Label(L("가져오기", "Import"), systemImage: "plus") }
                    .buttonStyle(.borderless)
                    .help(L("영상, 이미지, 오디오 가져오기  ⌘I", "Import video, images and audio  ⌘I"))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Divider()

            ScrollView {
                if model.project.assets.isEmpty {
                    emptyHint
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(model.project.assets) { asset in
                            tile(asset)
                        }
                    }
                    .padding(12)
                }
                Text(L("두 번 누르면 타임라인 끝에 넣고, 끌어서 원하는 자리에 놓을 수 있어요. 한 번 누르고 ⌫로 지웁니다. Finder에서 파일을 끌어와도 됩니다.", "Double-click to add to the end, or drag onto the timeline. Click and press ⌫ to remove. You can also drop files from Finder."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
            }
        }
        .background(dropTargeted ? Color.accentColor.opacity(0.08) : Color(nsColor: .controlBackgroundColor))
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter { AssetDrag.id(from: $0) == nil }
            guard !files.isEmpty else { return false }
            Task { await model.importFiles(files) }
            return true
        } isTargeted: { dropTargeted = $0 }
        .confirmationDialog(L("라이브러리에서 지울까요?", "Remove from the library?"),
                            isPresented: Binding(get: { model.pendingAssetRemoval != nil }, set: { if !$0 { model.pendingAssetRemoval = nil } }),
                            presenting: model.pendingAssetRemoval.flatMap { model.project.asset($0) }) { asset in
            Button(L("지우기 (타임라인에서 \(model.project.usageCount(of: asset.id))곳도 함께)", "Remove (and \(model.project.usageCount(of: asset.id)) uses on the timeline)"), role: .destructive) {
                model.removeAsset(asset.id)
            }
        } message: { asset in
            Text(L("\(asset.name)을(를) 쓰는 클립도 타임라인에서 사라집니다. 원본 파일은 지우지 않습니다.", "Clips that use \(asset.name) are removed from the timeline too. The original file is kept."))
        }
    }

    private var emptyHint: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.and.arrow.down.on.square").font(.largeTitle).foregroundStyle(.secondary)
            Text(L("영상·이미지·오디오를\n여기로 끌어다 놓으세요", "Drop videos, images\nand audio here")).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func tile(_ asset: MediaAsset) -> some View {
        let used = model.project.usageCount(of: asset.id) > 0
        return VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let poster = model.posters[asset.id] {
                        Image(decorative: poster, scale: 1).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            LinearGradient(colors: asset.kind == .audio ? [.teal, .blue] : [.gray.opacity(0.4), .gray.opacity(0.6)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                            Image(systemName: icon(asset)).font(.title2).foregroundStyle(.white)
                        }
                    }
                }
                .frame(height: 64)
                .frame(maxWidth: .infinity)
                .clipped()
                if asset.kind != .image {
                    Text(timecode(asset.duration))
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Capsule().fill(.black.opacity(0.6)))
                        .foregroundStyle(.white)
                        .padding(4)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(alignment: .topLeading) {
                if asset.isRecording {
                    Text(L("녹화", "Recording")).font(.system(size: 9, weight: .bold)).padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Capsule().fill(Color.red)).foregroundStyle(.white).padding(4)
                }
            }
            HStack(spacing: 3) {
                Image(systemName: icon(asset)).font(.caption2).foregroundStyle(.secondary)
                Text(asset.name).font(.caption).lineLimit(1).truncationMode(.middle)
                if used { Circle().fill(Color.accentColor).frame(width: 5, height: 5).help(L("타임라인에서 쓰는 중", "Used on the timeline")) }
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 9).fill(hoveredAsset == asset.id ? Color.primary.opacity(0.08) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(model.selection == .asset(asset.id) ? Color.accentColor : .clear, lineWidth: 2))
        .contentShape(Rectangle())
        .onHover { hoveredAsset = $0 ? asset.id : (hoveredAsset == asset.id ? nil : hoveredAsset) }
        .pointerStyle(.grabIdle)
        .onTapGesture(count: 2) { model.addToTimeline(asset.id) }
        .onTapGesture { model.selection = .asset(asset.id) }
        .draggable(AssetDrag.url(asset.id)) {
            Label(asset.name, systemImage: icon(asset)).padding(6).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
        }
        .contextMenu {
            Button(asset.kind == .audio ? L("오디오 트랙에 넣기", "Add to audio track") : L("타임라인 끝에 넣기", "Add to end of timeline")) { model.addToTimeline(asset.id) }
            if asset.kind == .video, asset.hasAudio {
                Button(L("소리만 오디오 트랙에 넣기", "Add only its sound to the audio track")) { model.addSoundToTimeline(asset.id) }
            }
            Button(L("Finder에서 보기", "Show in Finder")) { model.revealAsset(asset.id) }
            Divider()
            Button(L("라이브러리에서 지우기", "Remove from Library"), role: .destructive) {
                model.selection = .asset(asset.id)
                model.deleteSelection()
            }
        }
        .help(asset.name)
    }

    private func icon(_ asset: MediaAsset) -> String {
        switch asset.kind {
        case .video: return asset.isRecording ? "record.circle" : "film"
        case .image: return "photo"
        case .audio: return "music.note"
        }
    }
}
