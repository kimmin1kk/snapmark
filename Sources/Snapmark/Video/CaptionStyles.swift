import Foundation
import SnapmarkCore

/// 자막 스타일 목록: 기본 4개 + 내가 저장한 것 (UserDefaults, 모든 프로젝트에서 쓴다)
@MainActor
enum CaptionStyles {
    private static let key = "captionStyles.custom"

    static var custom: [CaptionStyle] {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
            return (try? JSONDecoder().decode([CaptionStyle].self, from: data)) ?? []
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    static var all: [CaptionStyle] { CaptionStyle.builtIn + custom }

    static func title(_ style: CaptionStyle) -> String {
        switch style.id {
        case CaptionStyle.classic.id: return L("기본 (상자)", "Classic (box)")
        case CaptionStyle.bold.id: return L("굵은 노랑 (테두리)", "Bold yellow (outline)")
        case CaptionStyle.minimal.id: return L("작은 흰 글자 (테두리)", "Minimal (outline)")
        case CaptionStyle.top.id: return L("위쪽 제목", "Top title")
        default: return style.name
        }
    }

    /// 텍스트 하나의 모양을 "내 스타일 N"으로 저장한다
    @discardableResult
    static func save(from text: TextOverlay) -> CaptionStyle {
        var list = custom
        let style = CaptionStyle(from: text, name: L("내 스타일 \(list.count + 1)", "My style \(list.count + 1)"))
        list.append(style)
        custom = list
        return style
    }

    static func delete(_ style: CaptionStyle) {
        custom = custom.filter { $0.id != style.id }
    }
}
