import Carbon.HIToolbox
import Foundation

/// 전역 단축키. Carbon의 RegisterEventHotKey는 손쉬운 사용(Accessibility) 권한 없이 동작한다.
/// 다른 앱이 같은 조합을 이미 쓰고 있으면 등록에 실패하고 init이 nil을 돌려준다.
/// 앱 전체에 이벤트 핸들러 하나를 두고, 눌린 단축키의 번호로 해당 HotKey를 찾아 부른다.
final class HotKey {
    private static var registry: [UInt32: HotKey] = [:]
    private static var nextID: UInt32 = 1
    private static var handlerInstalled = false

    private var hotKeyRef: EventHotKeyRef?
    private let id: UInt32
    private let action: () -> Void

    init?(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.action = action
        self.id = HotKey.nextID
        HotKey.nextID += 1
        guard HotKey.installHandlerIfNeeded() else { return nil }

        let hotKeyID = EventHotKeyID(signature: OSType(0x534E_4150), id: id) // "SNAP"
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        guard status == noErr else { return nil }
        HotKey.registry[id] = self
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        HotKey.registry[id] = nil
    }

    private static func installHandlerIfNeeded() -> Bool {
        if handlerInstalled { return true }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            let got = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard got == noErr, let hotKey = HotKey.registry[hotKeyID.id] else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async { hotKey.action() }
            return noErr
        }, 1, &spec, nil, nil)
        handlerInstalled = (status == noErr)
        return handlerInstalled
    }
}
