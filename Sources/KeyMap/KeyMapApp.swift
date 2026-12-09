import AppKit
import Sparkle
import SwiftUI

@main
@MainActor
final class KeyMapApp: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let model = KeyMapModel()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var updater: SPUStandardUpdaterController?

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
        let launchAtLogin = menu.addItem(withTitle: "Launch at Login",
                                         action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLogin.target = self
        if Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil {
            let updater = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil,
                                                       userDriverDelegate: nil)
            // GitHub's latest-release URL redirects to a different asset after each release.
            updater.updater.httpHeaders = ["Cache-Control": "no-cache"]
            updater.startUpdater()
            let checkUpdates = menu.addItem(withTitle: "Check for Updates…",
                                            action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)),
                                            keyEquivalent: "")
            checkUpdates.target = updater
            self.updater = updater
        }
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

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleLaunchAtLogin) {
            model.updateLoginStatus()
            switch model.loginStatus {
            case .enabled: item.state = .on
            case .requiresApproval: item.state = .mixed
            default: item.state = .off
            }
        }
        return true
    }

    @objc private func toggleLaunchAtLogin() {
        model.updateLoginStatus()
        let enabled = !model.launchAtLoginRequested
        let updated = model.setLaunchAtLogin(enabled)
        if !updated || model.loginStatus == .requiresApproval {
            showSettings()
        }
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
