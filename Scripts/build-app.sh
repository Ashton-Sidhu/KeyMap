#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
app="${KEYMAP_APP_PATH:-$PWD/dist/KeyMap.app}"
identity="${KEYMAP_SIGNING_IDENTITY:--}"
linker_flags=(-Xlinker -rpath -Xlinker '@executable_path/../Frameworks')

mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
if [[ "${KEYMAP_UNIVERSAL:-0}" == 1 ]]; then
    for arch in arm64 x86_64; do
        swift build -c release --triple "$arch-apple-macosx13.0" "${linker_flags[@]}"
    done
    arm_dir="$(swift build -c release --triple arm64-apple-macosx13.0 --show-bin-path)"
    intel_dir="$(swift build -c release --triple x86_64-apple-macosx13.0 --show-bin-path)"
    lipo -create "$arm_dir/KeyMap" "$intel_dir/KeyMap" -output "$app/Contents/MacOS/KeyMap"
    chmod 755 "$app/Contents/MacOS/KeyMap"
    binary_dir="$arm_dir"
else
    swift build -c release "${linker_flags[@]}"
    binary_dir="$(swift build -c release --show-bin-path)"
    install -m 755 "$binary_dir/KeyMap" "$app/Contents/MacOS/KeyMap"
fi

plist="$app/Contents/Info.plist"
install -m 644 Packaging/Info.plist "$plist"
if [[ -n "${KEYMAP_VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set CFBundleShortVersionString $KEYMAP_VERSION" "$plist"
    /usr/libexec/PlistBuddy -c "Set CFBundleVersion $KEYMAP_VERSION" "$plist"
fi

framework="$app/Contents/Frameworks/Sparkle.framework"
ditto "$binary_dir/Sparkle.framework" "$framework"
install -m 644 .build/artifacts/keymap/Sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE.txt"
helpers="$framework/Versions/Current"
sign_args=(--force --sign "$identity")
if [[ "$identity" == - ]]; then
    # Source builds may contain local changes and should stay off the release feed.
    /usr/libexec/PlistBuddy -c 'Delete SUFeedURL' "$plist"
else
    sign_args+=(--options runtime --timestamp)
fi

# Sparkle's downloader may carry sandbox entitlements of its own.
codesign "${sign_args[@]}" --preserve-metadata=entitlements "$helpers/XPCServices/Downloader.xpc"
codesign "${sign_args[@]}" "$helpers/XPCServices/Installer.xpc"
codesign "${sign_args[@]}" "$helpers/Autoupdate"
codesign "${sign_args[@]}" "$helpers/Updater.app"
codesign "${sign_args[@]}" "$framework"
codesign "${sign_args[@]}" "$app"
codesign --verify --deep --strict --all-architectures "$app"
printf 'Built %s\n' "$app"
