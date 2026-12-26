import Carbon.HIToolbox
import DiveCore

@MainActor
final class Hotkey {
    private static weak var current: Hotkey?

    private let onPress: () -> Void
    private let onRelease: () -> Void
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(onPress: @escaping () -> Void, onRelease: @escaping () -> Void) {
        self.onPress = onPress
        self.onRelease = onRelease
        Hotkey.current = self
        var kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                let isPress = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                Task { @MainActor in isPress ? Hotkey.current?.onPress() : Hotkey.current?.onRelease() }
                return noErr
            }, 2, &kinds, nil, &handler)
    }

    func use(_ combo: KeyCombo) -> Bool {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        let identity = EventHotKeyID(signature: 0x4449_5645, id: 1)
        let status = RegisterEventHotKey(
            UInt32(combo.key.code), Hotkey.flags(combo.modifiers), identity, GetApplicationEventTarget(), 0, &reference)
        return status == noErr
    }

    private static func flags(_ modifiers: Set<KeyCombo.Modifier>) -> UInt32 {
        var flags = 0
        if modifiers.contains(.command) { flags |= cmdKey }
        if modifiers.contains(.option) { flags |= optionKey }
        if modifiers.contains(.control) { flags |= controlKey }
        if modifiers.contains(.shift) { flags |= shiftKey }
        return UInt32(flags)
    }
}
