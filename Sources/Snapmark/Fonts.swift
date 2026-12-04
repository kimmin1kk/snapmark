import AppKit
import SnapmarkCore

/// 텍스트 도구 서체 목록의 한 줄. name은 PostScript 이름, nil이면 시스템 서체(굵게)
struct FontChoice: Equatable {
    let name: String?
    let title: String

    /// 자주 쓸 만한 서체. 이 맥에 깔린 것만 목록에 보인다
    static let curated: [FontChoice] = [
        FontChoice(name: nil, title: "시스템 서체"),
        FontChoice(name: "AppleSDGothicNeo-Bold", title: "Apple SD 산돌고딕 Neo"),
        FontChoice(name: "NanumGothicBold", title: "나눔고딕"),
        FontChoice(name: "NanumMyeongjoBold", title: "나눔명조"),
        FontChoice(name: "NanumPen", title: "나눔손글씨 펜"),
        FontChoice(name: "NanumBrush", title: "나눔손글씨 붓"),
        FontChoice(name: "BMJUAOTF", title: "배달의민족 주아"),
        FontChoice(name: "HelveticaNeue-Bold", title: "Helvetica Neue"),
        FontChoice(name: "AvenirNext-Bold", title: "Avenir Next"),
        FontChoice(name: "Futura-Bold", title: "Futura"),
        FontChoice(name: "Georgia-Bold", title: "Georgia"),
        FontChoice(name: "MarkerFelt-Wide", title: "Marker Felt"),
        FontChoice(name: "Menlo-Bold", title: "Menlo"),
    ]

    /// 깔린 서체만. 지금 서체가 목록에 없으면(서체 패널에서 고른 경우) 두 번째 줄에 넣는다
    static func available(including current: String?) -> [FontChoice] {
        var list = curated.filter { $0.name == nil || NSFont(name: $0.name!, size: 12) != nil }
        if let current, !list.contains(where: { $0.name == current }), let font = NSFont(name: current, size: 12) {
            list.insert(FontChoice(name: current, title: font.displayName ?? current), at: 1)
        }
        return list
    }

    static func title(for name: String?) -> String {
        available(including: name).first { $0.name == name }?.title ?? "시스템 서체"
    }

    func font(size: CGFloat) -> NSFont { Renderer.font(size: size, name: name) as NSFont }
}

/// 마지막에 쓴 텍스트 서체를 기억한다
enum FontMemory {
    private static let key = "textFont"

    static var last: String? {
        get { UserDefaults.standard.string(forKey: key) }
        set {
            if let newValue { UserDefaults.standard.set(newValue, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        }
    }
}
