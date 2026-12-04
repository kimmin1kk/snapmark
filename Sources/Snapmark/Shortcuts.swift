import AppKit
import Carbon.HIToolbox
import SnapmarkCore
import SwiftUI

/// 전역 단축키 설정 (UserDefaults). 바뀌면 알림을 보내 AppDelegate가 다시 등록한다
enum ShortcutStore {
    static let changed = Notification.Name("SnapmarkShortcutsChanged")

    private static func key(_ a: ShortcutAction) -> String { "shortcut.\(a.rawValue)" }

    static func shortcut(for a: ShortcutAction) -> Shortcut {
        guard let data = UserDefaults.standard.data(forKey: key(a)),
              let s = try? JSONDecoder().decode(Shortcut.self, from: data), s.isValid else { return a.defaultShortcut }
        return s
    }

    static func set(_ s: Shortcut, for a: ShortcutAction) {
        if s == a.defaultShortcut {
            UserDefaults.standard.removeObject(forKey: key(a))
        } else if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: key(a))
        }
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static var all: [ShortcutAction: Shortcut] {
        Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map { ($0, shortcut(for: $0)) })
    }

    static func display(_ a: ShortcutAction) -> String { shortcut(for: a).display }
}

extension Shortcut {
    /// Carbon RegisterEventHotKey용 보조키
    var carbonModifiers: Int {
        (command ? cmdKey : 0) | (option ? optionKey : 0) | (control ? controlKey : 0) | (shift ? shiftKey : 0)
    }

    var cocoaModifiers: NSEvent.ModifierFlags {
        var f: NSEvent.ModifierFlags = []
        if command { f.insert(.command) }
        if option { f.insert(.option) }
        if control { f.insert(.control) }
        if shift { f.insert(.shift) }
        return f
    }

    /// 메뉴 항목에 보일 키 글자 (메뉴는 이 글자와 보조키로 단축키를 그린다)
    var menuKeyEquivalent: String {
        if let f = Shortcut.functionKeys[keyCode], let n = Int(f.dropFirst()), let scalar = UnicodeScalar(NSF1FunctionKey + n - 1) {
            return String(Character(scalar))
        }
        if keyCode == kVK_Space { return " " }
        return Shortcut.keyName(keyCode)?.lowercased() ?? ""
    }

    /// 키 입력 이벤트 → 단축키 (보조키는 ⌘⌥⌃⇧만 본다)
    init(event: NSEvent) {
        let f = event.modifierFlags
        self.init(keyCode: Int(event.keyCode), command: f.contains(.command), option: f.contains(.option),
                  control: f.contains(.control), shift: f.contains(.shift))
    }
}

extension ShortcutAction {
    var title: String {
        switch self {
        case .capture: return L("영역 캡처", "Capture area")
        case .record: return L("화면 녹화 시작·멈춤", "Start / stop recording")
        case .pause: return L("녹화 일시정지·계속", "Pause / resume recording")
        }
    }
}

// MARK: - 설정 창

/// 단축키 바꾸기 창. 칸을 누르고 새 조합을 누르면 바로 등록해 보고, 안 되면 이유를 보여 준다
@MainActor
final class ShortcutSettingsWindow {
    static let shared = ShortcutSettingsWindow()
    private var window: NSWindow?

    /// register: 동작에 단축키를 등록해 보고 성공 여부를 돌려준다 / suspend: 입력받는 동안 전역 단축키를 잠시 끈다
    var register: ((ShortcutAction, Shortcut) -> Bool)?
    var suspend: ((Bool) -> Void)?

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let view = ShortcutSettingsView(register: { [weak self] a, s in self?.register?(a, s) ?? false },
                                        suspend: { [weak self] on in self?.suspend?(on) })
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 250), styleMask: [.titled, .closable],
                         backing: .buffered, defer: false)
        w.title = L("단축키", "Shortcuts")
        w.contentView = NSHostingView(rootView: view)
        w.isReleasedWhenClosed = false
        w.center()
        window = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

private struct ShortcutSettingsView: View {
    let register: (ShortcutAction, Shortcut) -> Bool
    let suspend: (Bool) -> Void

    @State private var current = ShortcutStore.all
    @State private var listening: ShortcutAction?
    @State private var message: (ShortcutAction, String)?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(ShortcutAction.allCases, id: \.self) { action in
                HStack {
                    Text(action.title).frame(width: 170, alignment: .leading)
                    Button {
                        listening == action ? stopListening() : startListening(action)
                    } label: {
                        Text(listening == action ? L("새 단축키를 누르세요…", "Press the new shortcut…") : (current[action]?.display ?? ""))
                            .font(.system(.body, design: .rounded).weight(.semibold))
                            .frame(width: 150)
                    }
                    .buttonStyle(.bordered)
                    .tint(listening == action ? .accentColor : nil)
                    Button(L("기본값", "Default")) { apply(action.defaultShortcut, to: action) }
                        .controlSize(.small)
                        .disabled(current[action] == action.defaultShortcut)
                }
                if let message, message.0 == action {
                    Text(message.1).font(.caption).foregroundStyle(.red).padding(.leading, 170)
                }
            }
            Divider()
            Text(L("⌘ ⌥ ⌃ 중 하나와 함께 누르세요 (F키는 혼자도 됩니다). Esc는 취소. 다른 앱이 이미 쓰는 조합은 등록되지 않습니다.",
                   "Use ⌘, ⌥ or ⌃ with a key (F-keys work alone). Esc cancels. Combinations already taken by another app can't be registered."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 440)
        .onDisappear { stopListening() }
    }

    private func startListening(_ action: ShortcutAction) {
        stopListening()
        listening = action
        message = nil
        suspend(true) // 지금 단축키를 누르면 전역 단축키가 먼저 가로채지 않게
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopListening()
                return nil
            }
            let s = Shortcut(event: event)
            guard s.isValid else {
                message = (action, L("\(s.display)는 쓸 수 없어요. ⌘ ⌥ ⌃ 중 하나를 같이 누르세요.", "\(s.display) can't be used. Add ⌘, ⌥ or ⌃."))
                return nil
            }
            apply(s, to: action)
            stopListening()
            return nil
        }
    }

    private func stopListening() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if listening != nil { suspend(false) }
        listening = nil
    }

    private func apply(_ s: Shortcut, to action: ShortcutAction) {
        if let other = ShortcutAction.conflict(for: s, excluding: action, in: current) {
            message = (action, L("이미 '\(other.title)'에 쓰는 키입니다.", "Already used for “\(other.title)”."))
            return
        }
        if register(action, s) {
            ShortcutStore.set(s, for: action)
            current = ShortcutStore.all
            message = nil
        } else {
            message = (action, L("\(s.display)는 다른 앱이 쓰고 있어서 등록하지 못했어요.", "\(s.display) is taken by another app."))
        }
    }
}
