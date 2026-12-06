import AppKit
import SwiftUI

@main
@MainActor
final class KeyMapApp: NSObject, NSApplicationDelegate {
    private let model = KeyMapModel()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    static func main() {
        let app = NSApplication.shared
        let delegate = KeyMapApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let symbol = NSImage(systemSymbolName: "command.square", accessibilityDescription: "KeyMap")
            ?? NSImage(systemSymbolName: "command", accessibilityDescription: "KeyMap")
        let icon = symbol?.withSymbolConfiguration(.init(pointSize: 16, weight: .medium))
        icon?.isTemplate = true
        item.button?.image = icon
        item.button?.toolTip = "KeyMap"
        let menu = NSMenu()
        let settings = menu.addItem(withTitle: "Edit Shortcuts…",
                                    action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(.separator())
        let quit = menu.addItem(withTitle: "Quit KeyMap", action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q")
        quit.target = NSApp
        item.menu = menu
        statusItem = item

        if !UserDefaults.standard.bool(forKey: "openedSettings") {
            showSettings()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    @objc private func showSettings() {
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 450),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
            window.title = "KeyMap"
            window.minSize = NSSize(width: 560, height: 380)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(model: model))
            window.setFrameAutosaveName("KeyMap Settings")
            if !window.setFrameUsingName("KeyMap Settings") { window.center() }
            settingsWindow = window
        }
        UserDefaults.standard.set(true, forKey: "openedSettings")
        model.updateLoginStatus()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
