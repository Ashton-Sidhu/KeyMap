import AppKit
import Carbon

struct Shortcut: Codable, Hashable {
    let keyCode: UInt32
    let modifiers: UInt32
    let keyLabel: String

    var displayName: String {
        let symbols: [(Int, String)] = [
            (controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")
        ]
        return symbols.filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + keyLabel
    }

    func matches(_ other: Shortcut) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    init?(event: NSEvent) {
        let flags = event.modifierFlags
        let supported: [(NSEvent.ModifierFlags, Int)] = [
            (.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)
        ]
        let modifiers = supported.reduce(UInt32(0)) { value, modifier in
            flags.contains(modifier.0) ? value | UInt32(modifier.1) : value
        }
        let code = Int(event.keyCode)
        // Shift alone still types ordinary characters and should stay available system-wide.
        guard modifiers & UInt32(cmdKey | optionKey | controlKey) != 0 ||
                Self.functionKeys.contains(code) else { return nil }
        guard let label = Self.specialKeys[code] ?? Self.keyLabel(for: event) else { return nil }
        self.keyCode = UInt32(code)
        self.modifiers = modifiers
        self.keyLabel = label
    }

    private static func keyLabel(for event: NSEvent) -> String? {
        let characters = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers
        guard let characters, !characters.isEmpty,
              characters.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else {
            return nil
        }
        let label = characters.uppercased()
        if event.modifierFlags.contains(.numericPad), (kVK_ANSI_Keypad0...kVK_ANSI_Keypad9).contains(Int(event.keyCode)) {
            return "Pad \(label)"
        }
        return label
    }

    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20
    ]

    private static let specialKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Tab: "Tab", kVK_Return: "Return", kVK_Escape: "Esc",
        kVK_Delete: "Delete", kVK_ForwardDelete: "Forward Delete", kVK_ANSI_KeypadEnter: "Pad Enter",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_DownArrow: "↓", kVK_UpArrow: "↑",
        kVK_Home: "Home", kVK_End: "End", kVK_PageUp: "Page Up", kVK_PageDown: "Page Down",
        kVK_ANSI_KeypadClear: "Pad Clear"
    ].merging(Dictionary(uniqueKeysWithValues: functionKeys.enumerated().map { ($1, "F\($0 + 1)") })) {
        _, functionLabel in functionLabel
    }
}
