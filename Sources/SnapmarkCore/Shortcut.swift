import Foundation

/// 전역 단축키 하나: 물리 키(keyCode, 미국 배열 기준)와 보조키
public struct Shortcut: Codable, Equatable, Hashable, Sendable {
    public var keyCode: Int
    public var command: Bool
    public var option: Bool
    public var control: Bool
    public var shift: Bool

    public init(keyCode: Int, command: Bool = false, option: Bool = false, control: Bool = false, shift: Bool = false) {
        self.keyCode = keyCode; self.command = command; self.option = option; self.control = control; self.shift = shift
    }

    /// 화면에 보이는 모양: macOS 메뉴 순서(⌃⌥⇧⌘) + 키 이름. 예: "⌥⇧R"
    public var display: String {
        (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "") + (Self.keyName(keyCode) ?? "?")
    }

    /// 콘티 실행기에서 쓰는 이름. 예: "opt+shift+r"
    public var storyboardName: String {
        var parts: [String] = []
        if command { parts.append("cmd") }
        if option { parts.append("opt") }
        if control { parts.append("ctrl") }
        if shift { parts.append("shift") }
        parts.append(Self.keyName(keyCode)?.lowercased() ?? "?")
        return parts.joined(separator: "+")
    }

    public var isFunctionKey: Bool { Self.functionKeys[keyCode] != nil }

    /// 전역 단축키로 쓸 수 있는지: 아는 키이고, ⌘·⌥·⌃ 중 하나가 있거나 F키 (Shift만으로는 글자 입력과 겹친다)
    public var isValid: Bool {
        Self.keyName(keyCode) != nil && (command || option || control || isFunctionKey)
    }

    /// keyCode → 표시 이름 (글자는 대문자)
    public static func keyName(_ code: Int) -> String? { keys[code] ?? functionKeys[code] }

    // Carbon kVK_* 값 (Events.h). 코어 모듈은 Carbon을 쓰지 않아 숫자로 적는다
    public static let keys: [Int: String] = [
        0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H", 34: "I", 38: "J", 40: "K", 37: "L", 46: "M",
        45: "N", 31: "O", 35: "P", 12: "Q", 15: "R", 1: "S", 17: "T", 32: "U", 9: "V", 13: "W", 7: "X", 16: "Y", 6: "Z",
        29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9",
        27: "-", 24: "=", 33: "[", 30: "]", 41: ";", 39: "'", 43: ",", 47: ".", 44: "/", 42: "\\", 50: "`",
        49: "Space",
    ]
    public static let functionKeys: [Int: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
    ]
}

/// 바꿀 수 있는 전역 단축키
public enum ShortcutAction: String, CaseIterable, Codable, Sendable {
    case capture, record, pause

    public var defaultShortcut: Shortcut {
        switch self {
        case .capture: return Shortcut(keyCode: 0, option: true)                // ⌥A
        case .record: return Shortcut(keyCode: 15, option: true, shift: true)   // ⌥⇧R
        case .pause: return Shortcut(keyCode: 35, option: true, shift: true)    // ⌥⇧P
        }
    }
}

extension ShortcutAction {
    /// 이미 다른 동작에 쓰는 조합이면 그 동작
    public static func conflict(for shortcut: Shortcut, excluding action: ShortcutAction,
                                in current: [ShortcutAction: Shortcut]) -> ShortcutAction? {
        allCases.first { $0 != action && current[$0] == shortcut }
    }
}
