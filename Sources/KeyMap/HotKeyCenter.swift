import Carbon
import Foundation

@MainActor
final class HotKeyCenter {
    private static let signature: OSType = 0x4B4D4150 // KMAP
    private var handler: EventHandlerRef?
    private var handlerStatus: OSStatus = OSStatus(eventInternalErr)
    private var nextID: UInt32 = 1
    private var registrations: [UInt32: (reference: EventHotKeyRef, bindingID: UUID)] = [:]
    private var pressed: Set<UInt32> = []
    var onPress: ((UUID) -> Void)?

    init() {
        let events = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        handlerStatus = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var hotKey = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            guard result == noErr, hotKey.signature == 0x4B4D4150 else {
                return OSStatus(eventNotHandledErr)
            }
            let center = Unmanaged<HotKeyCenter>.fromOpaque(context).takeUnretainedValue()
            let isPress = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            // The application Carbon event target is serviced by the main run loop.
            MainActor.assumeIsolated { center.receive(hotKey.id, isPress: isPress) }
            return noErr
        }, events.count, events, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    deinit {
        for registration in registrations.values { UnregisterEventHotKey(registration.reference) }
        if let handler { RemoveEventHandler(handler) }
    }

    func register(_ shortcut: Shortcut, for bindingID: UUID) -> OSStatus {
        guard handlerStatus == noErr else { return handlerStatus }
        let id = nextID
        nextID += 1
        let hotKey = EventHotKeyID(signature: Self.signature, id: id)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, hotKey,
                                         GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &reference)
        if let reference, status == noErr {
            registrations[id] = (reference, bindingID)
        }
        return status
    }

    func unregisterAll() {
        for registration in registrations.values { UnregisterEventHotKey(registration.reference) }
        registrations.removeAll()
        pressed.removeAll()
    }

    private func receive(_ id: UInt32, isPress: Bool) {
        guard let registration = registrations[id] else { return }
        if isPress {
            if pressed.insert(id).inserted { onPress?(registration.bindingID) }
        } else {
            pressed.remove(id)
        }
    }
}
