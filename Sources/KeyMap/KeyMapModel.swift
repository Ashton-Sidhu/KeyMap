import AppKit
import Carbon
import ServiceManagement
import UniformTypeIdentifiers

struct AppTarget: Codable, Equatable {
    let name: String
    let bundleIdentifier: String
    let path: String

    var url: URL? {
        let selectedURL = URL(fileURLWithPath: path)
        if Bundle(url: selectedURL)?.bundleIdentifier == bundleIdentifier { return selectedURL }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
    }
}

struct Binding: Identifiable, Codable {
    let id: UUID
    let app: AppTarget
    var shortcut: Shortcut
}

enum HotKeyAction: String, Codable, CaseIterable {
    case show
    case toggle

    var title: String {
        switch self {
        case .show: "Always Show"
        case .toggle: "Toggle Visibility"
        }
    }
}

private struct Configuration: Codable {
    var bindings: [Binding] = []
    var action: HotKeyAction = .toggle
}

@MainActor
final class KeyMapModel: ObservableObject {
    @Published private var configuration = Configuration()
    @Published private(set) var registrationIssues: [UUID: String] = [:]
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published var alert: String?

    private let hotKeys = HotKeyCenter()
    private let configURL = URL.applicationSupportDirectory
        .appendingPathComponent("KeyMap", isDirectory: true)
        .appendingPathComponent("Shortcuts.json")
    private var canSave = true

    var bindings: [Binding] { configuration.bindings }
    var launchAtLoginRequested: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    init() {
        do {
            configuration = try JSONDecoder().decode(Configuration.self, from: Data(contentsOf: configURL))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // First launch starts with an empty configuration.
        } catch {
            canSave = false
            alert = "KeyMap couldn’t read its shortcuts. The settings file is still in ~/Library/Application Support/KeyMap."
        }

        hotKeys.onPress = { [weak self] id in
            guard let self, let entry = self.bindings.first(where: { $0.id == id }) else { return }
            self.open(entry.app, toggle: self.configuration.action == .toggle)
        }
        refreshShortcuts()
    }

    var action: HotKeyAction {
        get { configuration.action }
        set {
            var updated = configuration
            updated.action = newValue
            _ = save(updated)
        }
    }

    func chooseApplication() -> AppTarget? {
        let picker = NSOpenPanel()
        picker.title = "Choose an Application"
        picker.prompt = "Choose"
        picker.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        picker.allowedContentTypes = [.applicationBundle]
        guard picker.runModal() == .OK, let url = picker.url else { return nil }
        guard let bundle = Bundle(url: url), let identifier = bundle.bundleIdentifier else {
            alert = "KeyMap couldn’t read the selected application."
            return nil
        }
        let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
        return AppTarget(name: name, bundleIdentifier: identifier, path: url.path)
    }

    func assign(_ shortcut: Shortcut, to app: AppTarget, editing id: UUID?) -> String? {
        if let other = bindings.first(where: { $0.id != id && $0.shortcut.matches(shortcut) }) {
            return "This shortcut is already assigned to \(other.app.name)."
        }

        var updated = configuration
        if let id, let index = updated.bindings.firstIndex(where: { $0.id == id }) {
            updated.bindings[index].shortcut = shortcut
        } else {
            updated.bindings.append(Binding(id: UUID(), app: app, shortcut: shortcut))
        }
        if let error = save(updated, reportError: false) { return error }
        refreshShortcuts()
        return nil
    }

    func remove(_ entry: Binding) {
        var updated = configuration
        updated.bindings.removeAll { $0.id == entry.id }
        if save(updated) == nil { refreshShortcuts() }
    }

    func pauseShortcuts() {
        hotKeys.unregisterAll()
    }

    func refreshShortcuts() {
        hotKeys.unregisterAll()
        var issues: [UUID: String] = [:]
        for entry in bindings {
            let status = hotKeys.register(entry.shortcut, for: entry.id)
            if status == OSStatus(eventHotKeyExistsErr) {
                issues[entry.id] = "Shortcut is in use by another app or macOS."
            } else if status != noErr {
                issues[entry.id] = "macOS couldn’t register this shortcut (\(status))."
            }
        }
        registrationIssues = issues
    }

    func open(_ app: AppTarget, toggle: Bool = false) {
        let workspace = NSWorkspace.shared
        if toggle, let active = workspace.frontmostApplication, active.bundleIdentifier == app.bundleIdentifier {
            active.hide()
            return
        }
        guard let url = app.url else {
            alert = "\(app.name) couldn’t be found. Add it again from its new location."
            return
        }
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        workspace.openApplication(at: url, configuration: options) { [weak self] _, error in
            if let error {
                Task { @MainActor in self?.alert = "Couldn’t open \(app.name). \(error.localizedDescription)" }
            }
        }
    }

    func updateLoginStatus() {
        loginStatus = SMAppService.mainApp.status
    }

    @discardableResult
    func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        defer { updateLoginStatus() }
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            return true
        } catch {
            alert = "Couldn’t change the login item. \(error.localizedDescription)"
            return false
        }
    }

    private func save(_ updated: Configuration, reportError: Bool = true) -> String? {
        let message: String
        if canSave {
            do {
                let directory = configURL.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                try encoder.encode(updated).write(to: configURL, options: .atomic)
                configuration = updated
                return nil
            } catch {
                message = "Couldn’t save the shortcuts. \(error.localizedDescription)"
            }
        } else {
            message = "Move or repair Shortcuts.json in ~/Library/Application Support/KeyMap and reopen KeyMap."
        }
        if reportError { alert = message }
        return message
    }
}
