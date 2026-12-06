#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
tag="${1:?Pass a release tag, for example v1.1.0}"
if [[ ! "$tag" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
    echo "Release tags must use vMAJOR.MINOR.PATCH." >&2
    exit 1
fi
: "${KEYMAP_SIGNING_IDENTITY:?Set the Developer ID Application signing identity}"

output="$PWD/dist/release-$tag"
app="$output/KeyMap.app"
archive="$output/KeyMap-$tag-macOS.zip"
mkdir -p "$output"
KEYMAP_VERSION="${tag#v}" KEYMAP_UNIVERSAL=1 KEYMAP_APP_PATH="$app" Scripts/build-app.sh
lipo "$app/Contents/MacOS/KeyMap" -verify_arch arm64 x86_64

notary_id="${APPLE_NOTARY_ID:-}"
notary_password="${APPLE_NOTARY_PASSWORD:-}"
if [[ -n "$notary_id" && -n "$notary_password" ]]; then
    team_id="$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
    echo "Submitting $tag for Apple notarization."
    ditto -c -k --keepParent "$app" "$archive"
    result="$(xcrun notarytool submit "$archive" --apple-id "$notary_id" --password "$notary_password" \
        --team-id "$team_id" --wait --timeout 20m --output-format json)"
    status="$(printf '%s' "$result" | plutil -extract status raw -)"
    if [[ "$status" != Accepted ]]; then
        submission="$(printf '%s' "$result" | plutil -extract id raw -)"
        xcrun notarytool log "$submission" --apple-id "$notary_id" --password "$notary_password" --team-id "$team_id"
        exit 1
    fi
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute "$app"
    note="Signed with Developer ID and notarized by Apple."
elif [[ -z "$notary_id" && -z "$notary_password" ]]; then
    echo "::warning::Apple notarization credentials are unavailable. Gatekeeper may block this release."
    note="Signed with Developer ID. Apple notarization is pending, so Gatekeeper may block the downloaded app."
else
    echo "Set both Apple notarization credentials or leave both empty." >&2
    exit 1
fi

# A staple changes the bundle and has to be included before signing the archive.
ditto -c -k --keepParent "$app" "$archive"

# Match the command-line tools to the pinned SwiftPM framework version.
sparkle_version=2.10.1
sparkle_checksum=1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
sparkle_dir="$PWD/dist/sparkle-$sparkle_version"
mkdir -p "$sparkle_dir"
if [[ ! -x "$sparkle_dir/bin/generate_appcast" ]]; then
    curl --fail --silent --show-error --location --retry 3 \
        "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz" \
        --output "$sparkle_dir/Sparkle.tar.xz"
    printf '%s  %s\n' "$sparkle_checksum" "$sparkle_dir/Sparkle.tar.xz" | shasum -a 256 -c
    tar -xf "$sparkle_dir/Sparkle.tar.xz" -C "$sparkle_dir" bin
fi

feed_args=(--maximum-deltas 0 --download-url-prefix "https://github.com/Ashton-Sidhu/KeyMap/releases/download/$tag/")
printf '# KeyMap %s\n\n%s\n' "${tag#v}" "$note" > "$output/KeyMap-$tag-macOS.md"
if [[ -f "$output/appcast.xml" ]]; then unlink "$output/appcast.xml"; fi
if [[ -n "${SPARKLE_ED_PRIVATE_KEY:-}" ]]; then
    printf '%s\n' "$SPARKLE_ED_PRIVATE_KEY" |
        "$sparkle_dir/bin/generate_appcast" "${feed_args[@]}" --ed-key-file - --embed-release-notes "$output"
else
    "$sparkle_dir/bin/generate_appcast" "${feed_args[@]}" --account keymap --embed-release-notes "$output"
fi
test -s "$output/appcast.xml"
xmllint --noout "$output/appcast.xml"
