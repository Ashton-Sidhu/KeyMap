import AppKit
import Carbon
import SwiftUI

private struct ShortcutEdit: Identifiable {
    let id = UUID()
    let app: AppTarget
    var entry: Binding?
}

struct SettingsView: View {
    @ObservedObject var model: KeyMapModel
    @State private var edit: ShortcutEdit?

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("App Shortcuts").font(.title2.weight(.semibold))
                    Text("Open or switch to your apps from anywhere.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    if let app = model.chooseApplication() {
                        edit = ShortcutEdit(app: app)
                    }
                } label: {
                    Label("Add App…", systemImage: "plus")
                }
                .controlSize(.large)
            }
            .padding(22)

            Divider()

            if model.bindings.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "keyboard").font(.system(size: 29)).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("No shortcuts yet").font(.headline)
                    Text("Add an app to assign its first shortcut.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.bindings) { entry in
                    shortcutRow(entry)
                }
                .listStyle(.plain)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Picker("When pressed", selection: SwiftUI.Binding(
                        get: { model.action }, set: { model.action = $0 }
                    )) {
                        ForEach(HotKeyAction.allCases, id: \.self) { action in
                            Text(action.title).tag(action)
                        }
                    }
                    .fixedSize()
                    .help("Toggle Visibility hides the app when it’s already in front.")

                    Spacer()

                    Toggle("Launch at login", isOn: SwiftUI.Binding(
                        get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                        set: model.setLaunchAtLogin
                    ))
                    .toggleStyle(.switch)
                }
                if model.loginStatus == .requiresApproval {
                    Text("Allow KeyMap in System Settings → General → Login Items & Extensions.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if !model.registrationIssues.isEmpty {
                    HStack {
                        Text("Release conflicting shortcuts in the other app, then retry.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Retry Shortcuts", action: model.refreshShortcuts)
                    }
                }
                if let alert = model.alert {
                    HStack {
                        Text(alert).font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Button("Dismiss") { model.alert = nil }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 15)
        }
        .frame(minWidth: 550, minHeight: 350)
        .sheet(item: $edit) { edit in
            ShortcutEditor(model: model, edit: edit)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            model.updateLoginStatus()
        }
    }

    private func shortcutRow(_ entry: Binding) -> some View {
        HStack(spacing: 11) {
            AppIcon(app: entry.app, size: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.app.name).fontWeight(.medium)
                if let issue = model.registrationIssues[entry.id] {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            Button {
                edit = ShortcutEdit(app: entry.app, entry: entry)
            } label: {
                Text(entry.shortcut.displayName)
                    .monospaced()
                    .padding(.horizontal, 5)
            }
            .accessibilityLabel("Edit shortcut for \(entry.app.name), \(entry.shortcut.displayName)")
            Menu {
                Button("Open \(entry.app.name)") { model.open(entry.app) }
                Button("Remove Shortcut", role: .destructive) { model.remove(entry) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Actions for \(entry.app.name)")
        }
        .padding(.vertical, 6)
    }
}

private struct AppIcon: View {
    let app: AppTarget
    let size: CGFloat

    var body: some View {
        Group {
            if let url = app.url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: "app.dashed").font(.system(size: size * 0.8))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct ShortcutEditor: View {
    @ObservedObject var model: KeyMapModel
    let edit: ShortcutEdit

    @Environment(\.dismiss) private var dismiss
    @State private var shortcut: Shortcut?
    @State private var monitor: Any?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 12) {
                AppIcon(app: edit.app, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(edit.app.name).font(.title3.weight(.semibold))
                    Text("Global shortcut").foregroundStyle(.secondary)
                }
            }

            Button {
                if monitor == nil { startRecording() }
                else { stopRecording() }
            } label: {
                Text(monitor != nil ? "Press a shortcut…" : shortcut?.displayName ?? "Record Shortcut")
                    .monospaced()
                    .frame(maxWidth: .infinity, minHeight: 27)
            }
            .controlSize(.large)
            .accessibilityHint("Click to record a keyboard shortcut.")

            if let error {
                Text(error).font(.callout).foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    guard let shortcut else { return }
                    if let issue = model.assign(shortcut, to: edit.app, editing: edit.entry?.id) {
                        error = issue
                    } else {
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(shortcut == nil || monitor != nil)
            }
        }
        .padding(22)
        .frame(width: 370)
        .onAppear {
            shortcut = edit.entry?.shortcut
            if shortcut == nil { startRecording() }
        }
        .onDisappear(perform: stopRecording)
    }

    private func startRecording() {
        guard monitor == nil else { return }
        error = nil
        model.pauseShortcuts()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == kVK_Escape,
               event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
                stopRecording()
            } else if !event.isARepeat, let recorded = Shortcut(event: event) {
                shortcut = recorded
                error = nil
                stopRecording()
            } else if !event.isARepeat {
                error = "Use Command, Option, or Control with a key, or use a function key."
            }
            return nil
        }
        if monitor == nil {
            error = "KeyMap couldn’t start recording."
            model.refreshShortcuts()
        }
    }

    private func stopRecording() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        model.refreshShortcuts()
    }
}
