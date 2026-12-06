# KeyMap

KeyMap is a macOS menu bar utility for assigning global keyboard shortcuts to apps. Pick an application, record a shortcut, and press it anywhere to launch the app or bring it to the front.

## Build and install

KeyMap requires macOS 13 or later. Download the universal build from [GitHub Releases](https://github.com/Ashton-Sidhu/KeyMap/releases/latest), extract it, and move KeyMap to Applications.

To build from source, use Xcode or the Xcode Command Line Tools with Swift 5.9 or later.

```sh
./Scripts/build-app.sh
```

Open `dist/KeyMap.app`. The build script uses a local ad-hoc signature and leaves automatic updates disabled on source builds. Use the ⌘ keycap in the menu bar to edit shortcuts or quit.

## Use KeyMap

1. Choose **Edit Shortcuts…** from the KeyMap menu.
2. Click **Add App…**, select an app, and press the shortcut you want to assign.
3. Click **Save**. Click an existing shortcut to change it, or use the row menu to remove it.
4. Choose **Toggle Visibility** to hide an app when it’s already in front, or **Always Show** to keep bringing it forward.
5. Turn on **Launch at login** to start KeyMap when you sign in.

Use Command, Option, or Control with a key, or use a function key. Shortcuts are stored by physical key position and apply across apps while KeyMap is running. KeyMap uses macOS global hotkey registration and needs no Accessibility or Input Monitoring permissions.

If another launcher is using the same shortcuts, either quit it or release the overlapping bindings there. Click **Retry Shortcuts** in KeyMap if macOS reported a conflict.

Settings are saved locally in `~/Library/Application Support/KeyMap/Shortcuts.json`. Back up that file to carry your shortcuts to another Mac.

## Updates and releases

GitHub release builds check for updates in the background once a day. KeyMap downloads and verifies signed updates using Sparkle and installs them when it can. Use **Check for Updates…** in the ⌘ menu for an immediate check. KeyMap 1.0.0 requires a one-time manual upgrade to install the updater.

To publish an update, push a newer `vMAJOR.MINOR.PATCH` tag pointing to a commit from `main`. The workflow builds both Mac architectures, signs the app, and publishes the ZIP and a signed Sparkle feed. It notarizes and staples the app when both Apple notarization credentials are configured. If notarization is configured and fails, the workflow stops before publishing.
