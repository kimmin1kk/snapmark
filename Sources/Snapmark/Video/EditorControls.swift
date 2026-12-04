import SwiftUI

/// 단축키 글자를 키캡 모양으로
struct KeyCap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.5))
    }
}

/// 도구 버튼: 마우스를 올리면 배경이 밝아지고 손가락 커서, 위에 이름과 단축키 말풍선이 바로 뜬다
@available(macOS 26.0, *)
struct HoverButton: View {
    let title: String?
    let icon: String
    let tip: String
    var shortcut: String?
    var disabled = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                if let title { Text(title) }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(hovering && !disabled ? Color.primary.opacity(0.12) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .onHover { hovering = $0 }
        .pointerStyle(disabled ? nil : .link)
        .overlay(alignment: .top) {
            if hovering {
                HStack(spacing: 6) {
                    Text(tip).font(.caption)
                    if let shortcut { KeyCap(text: shortcut) }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(.regularMaterial))
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                .fixedSize()
                .offset(y: -34)
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .zIndex(hovering ? 10 : 0)
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

/// 재생 막대 아래 단축키 안내 줄 (켜고 끌 수 있다)
struct ShortcutHints: View {
    private let items: [(String, String)] = [
        ("Space", L("재생", "Play")), ("S", L("나누기", "Split")), ("T", L("텍스트", "Text")), ("Z", L("확대", "Zoom")), ("M", L("모자이크", "Mosaic")), ("⌫", L("삭제", "Delete")),
        ("⌘C ⌘V", L("복사·붙여넣기", "Copy · Paste")), ("⌘D", L("복제", "Duplicate")), ("⌘X", L("잘라내기", "Cut")),
        ("← →", L("프레임 이동", "Step frames")), ("⌘Z", L("실행 취소", "Undo")), ("⌘+ ⌘−", L("타임라인 확대", "Timeline zoom")), ("⌘I", L("가져오기", "Import")), ("⌘E", L("내보내기", "Export")),
        (L("⌥ + 끝 끌기", "⌥ + drag edge"), L("속도 바꾸기", "Change speed")),
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(items, id: \.0) { key, label in
                    HStack(spacing: 4) {
                        KeyCap(text: key)
                        Text(label).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
        }
        .background(Color.primary.opacity(0.03))
    }
}
