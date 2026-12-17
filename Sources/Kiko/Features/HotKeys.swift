import AppKit
import Carbon.HIToolbox

/// System-wide shortcuts that work in any app, without any permission: ⌥⌘R recap, ⌥⌘M mute.
final class HotKeys {
    static let shared = HotKeys()
    private var actions: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef?] = []
    private var handler: EventHandlerRef?

    /// The shortcuts actually in use, for Settings (another app, such as Doki, may already own ⌥P / ⌥M).
    static var recapLabel = "⌥⌘R"
    static var muteLabel = "⌥⌘M"
    /// For the Test lab: did macOS accept each shortcut, and has a press ever reached Kiko?
    static var registered: [String: Bool] = [:]
    static var presses = 0

    /// Registers the shortcut; returns false if another app already owns it.
    @discardableResult
    func register(keyCode: Int, modifiers: Int, _ action: @escaping () -> Void) -> Bool {
        installHandler()
        let id = UInt32(actions.count + 1)
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x4B494B4F), id: id)   // 'KIKO'
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hkID, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr else { NowPlaying.log("hotkey \(keyCode)/\(modifiers) taken: \(status)"); return false }
        actions[id] = action
        refs.append(ref)
        return true
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async {
                HotKeys.presses += 1
                NowPlaying.log("hotkey pressed id=\(id)")
                HotKeys.shared.actions[id]?()
            }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}

extension Notification.Name {
    /// Sounds were switched on or off (menu button, shortcut or Settings).
    static let kikoSoundsChanged = Notification.Name("kikoSoundsChanged")
}
