import Carbon.HIToolbox
import FocuseeCore

/// Global shortcuts. This Carbon API is the supported way to register them without any permission.
@MainActor
final class HotkeyCenter {
    var onPress: ((ShortcutAction) -> Void)?
    private var refs: [EventHotKeyRef] = []
    private static let signature: OSType = 0x464F_4353 // "FOCS"

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard let context, let action = ShortcutAction(rawValue: id.id) else { return OSStatus(eventNotHandledErr) }
            let center = Unmanaged<HotkeyCenter>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { center.onPress?(action) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Replaces all shortcuts and returns the ones macOS refused, usually because another app has them.
    func register(_ shortcuts: Shortcuts?) -> Set<ShortcutAction> {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        var failed: Set<ShortcutAction> = []
        for action in ShortcutAction.allCases {
            guard let s = shortcuts?[action] else { continue }
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(s.keyCode, s.modifiers, EventHotKeyID(signature: Self.signature, id: action.rawValue),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) } else { failed.insert(action) }
        }
        return failed
    }
}
