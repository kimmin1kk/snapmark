import Foundation
import SnapmarkCore

/// 앱 화면 언어. 메뉴의 "언어 / Language"에서 고르고, 기본은 시스템 설정을 따른다
enum AppLanguage: String, CaseIterable {
    case system, ko, en

    static let key = "appLanguage"

    static var setting: AppLanguage {
        get { UserDefaults.standard.string(forKey: key).flatMap(AppLanguage.init(rawValue:)) ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    /// 지금 화면에 쓸 언어가 한국어인지 (시스템 설정이면 맥의 첫 번째 선호 언어를 본다)
    static var isKorean: Bool {
        switch setting {
        case .ko: return true
        case .en: return false
        case .system: return Locale.preferredLanguages.first?.hasPrefix("ko") ?? false
        }
    }
}

/// 화면 문구: 한국어와 영어를 나란히 적고, 지금 언어에 맞는 쪽을 쓴다.
/// (SwiftPM 패키지라 String Catalog로 앱 안에서 언어를 바로 바꾸기가 번거로워 이 방식을 쓴다)
func L(_ ko: String, _ en: String) -> String {
    AppLanguage.isKorean ? ko : en
}

extension AspectRatio {
    var localizedTitle: String {
        switch self {
        case .original: return L("원본", "Original")
        case .landscape16x9: return L("16:9 가로", "16:9 Landscape")
        case .portrait9x16: return L("9:16 세로 (쇼츠·릴스)", "9:16 Portrait (Shorts, Reels)")
        case .square: return L("1:1 정사각", "1:1 Square")
        case .classic4x3: return "4:3"
        }
    }
}
