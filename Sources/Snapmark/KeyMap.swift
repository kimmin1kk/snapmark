import AppKit
import Carbon.HIToolbox
import SnapmarkCore

/// 단축키를 글자가 아니라 키보드의 물리 키 위치(keyCode)로 읽는다.
/// 한글 입력 상태에서는 C 키가 "ㅊ"으로 들어와서 글자로 비교하면 단축키가 먹지 않기 때문이다.
/// 반환값은 미국 배열 기준 글자 (소문자, 숫자, "[", "]")
enum KeyMap {
    private static let table: [Int: String] = [
        kVK_ANSI_A: "a", kVK_ANSI_B: "b", kVK_ANSI_C: "c", kVK_ANSI_D: "d", kVK_ANSI_E: "e",
        kVK_ANSI_F: "f", kVK_ANSI_G: "g", kVK_ANSI_H: "h", kVK_ANSI_I: "i", kVK_ANSI_J: "j",
        kVK_ANSI_K: "k", kVK_ANSI_L: "l", kVK_ANSI_M: "m", kVK_ANSI_N: "n", kVK_ANSI_O: "o",
        kVK_ANSI_P: "p", kVK_ANSI_Q: "q", kVK_ANSI_R: "r", kVK_ANSI_S: "s", kVK_ANSI_T: "t",
        kVK_ANSI_U: "u", kVK_ANSI_V: "v", kVK_ANSI_W: "w", kVK_ANSI_X: "x", kVK_ANSI_Y: "y",
        kVK_ANSI_Z: "z",
        kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4", kVK_ANSI_5: "5",
        kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9", kVK_ANSI_0: "0",
        kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
    ]

    static func key(_ event: NSEvent) -> String? { table[Int(event.keyCode)] }

    /// 이름 → 키 코드 (콘티 실행기가 키를 누를 때). 글자·숫자 외에 return, esc, space, delete, tab, 화살표
    static func code(for name: String) -> Int? {
        let special: [String: Int] = [
            "return": kVK_Return, "enter": kVK_Return, "esc": kVK_Escape, "escape": kVK_Escape, "space": kVK_Space,
            "delete": kVK_Delete, "tab": kVK_Tab, "left": kVK_LeftArrow, "right": kVK_RightArrow,
            "up": kVK_UpArrow, "down": kVK_DownArrow,
        ]
        if let c = special[name] { return c }
        if let c = table.first(where: { $0.value == name })?.key { return c }
        // 그 밖의 키(F키, 기호): 단축키 표에서 찾는다
        return (Shortcut.keys.merging(Shortcut.functionKeys) { a, _ in a }).first { $0.value.lowercased() == name }?.key
    }
}
