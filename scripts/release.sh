#!/bin/bash
# Build with the signed-in Xcode account, notarize, and verify the exact ZIP that
# gets published. Rerun at the same commit to resume. See docs/RELEASING.md.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=nikstar/scratchpad-app
team=6RX8GEVB43
account=me.nikstar.Scratchpad

publish=false
if [[ $# -ne 0 ]]; then
    if [[ $# -ne 1 || "$1" != --publish ]]; then
        echo "Usage: scripts/release.sh [--publish]" >&2
        exit 2
    fi
    publish=true
fi

revision="$(git rev-parse HEAD)"
out="$PWD/build/releases/$revision"
mkdir -p "$out"
shlock -f "$out/release.lock" -p $$ || { echo "This revision is already being released." >&2; exit 1; }
work="$(mktemp -d "$out/work.XXXXXX")"
trap 'rm -rf "$work"; rm -f "$out/release.lock"' EXIT

archive="$out/Scratchpad.xcarchive"
if [[ ! -d "$archive" ]]; then
    # Build exactly the revision that will be tagged, even when other edits are in progress.
    mkdir "$work/source"
    git archive "$revision" | tar -x -C "$work/source"
    xcodebuild -quiet -project "$work/source/Scratchpad.xcodeproj" -scheme Scratchpad -configuration Release \
        -destination 'generic/platform=macOS' -derivedDataPath "$work/DerivedData" \
        -clonedSourcePackagesDirPath "$out/SourcePackages" -onlyUsePackageVersionsFromResolvedFile \
        -archivePath "$work/Scratchpad.xcarchive" -allowProvisioningUpdates \
        'ARCHS=arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
        DEVELOPMENT_TEAM="$team" CODE_SIGN_STYLE=Automatic 'CODE_SIGN_IDENTITY=Apple Development' archive
    mv "$work/Scratchpad.xcarchive" "$archive"
fi

if [[ ! -e "$out/submitted" ]]; then
    options="$work/export.plist"
    plutil -create xml1 "$options"
    plutil -insert method -string developer-id "$options"
    plutil -insert destination -string upload "$options"
    plutil -insert signingStyle -string automatic "$options"
    plutil -insert teamID -string "$team" "$options"
    plutil -insert manageAppVersionAndBuildNumber -bool NO "$options"
    xcodebuild -exportArchive -archivePath "$archive" -exportPath "$work/upload" \
        -exportOptionsPlist "$options" -allowProvisioningUpdates
    touch "$out/submitted"
fi

app="$out/export/Scratchpad.app"
if [[ ! -d "$app" ]]; then
    xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$work/export" || {
        echo "Not notarized yet. Run this command again at the same commit once Apple finishes." >&2
        exit 1
    }
    mv "$work/export" "$out/export"
fi

version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
build="$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")"
notes="docs/releases/$version.md"
git cat-file -e "$revision:$notes" || { echo "Commit release notes at $notes first." >&2; exit 1; }

name="Scratchpad-$version-macOS.zip"
if [[ ! -f "$out/$name" ]]; then
    ditto -c -k --sequesterRsrc --keepParent "$app" "$work/$name"
    mv "$work/$name" "$out/$name"
fi

# Check the app as a user would get it: extracted from the ZIP.
ditto -x -k "$out/$name" "$work/unpacked"
download="$work/unpacked/Scratchpad.app"
sparkleFramework="$download/Contents/Frameworks/Sparkle.framework/Versions/B"
codesign --verify --deep --strict "$download"
for code in "$download" "$sparkleFramework" "$sparkleFramework/Autoupdate" "$sparkleFramework/Updater.app" \
    "$sparkleFramework/XPCServices/Installer.xpc"; do
    signature="$(codesign -dvvv "$code" 2>&1)"
    grep -Fqx "TeamIdentifier=$team" <<<"$signature"
    grep -q '^Authority=Developer ID Application:' <<<"$signature"
    grep -Eq 'flags=.*\(.*runtime.*\)' <<<"$signature"
done
# Losing the sandbox would move the notes; losing the exceptions would break updates.
codesign -d --entitlements - --xml "$download" > "$work/entitlements.plist" 2>/dev/null
[[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$work/entitlements.plist")" == true ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.network.client' "$work/entitlements.plist")" == true ]]
for service in spks spki; do
    /usr/libexec/PlistBuddy -c 'Print :com.apple.security.temporary-exception.mach-lookup.global-name' \
        "$work/entitlements.plist" | grep -Fq "me.nikstar.Scratchpad-$service"
done
xcrun stapler validate "$download"
spctl --assess --type execute --verbose=2 "$download"
(cd "$out" && shasum -a 256 "$name" > "$name.sha256")

# Publish the signed feed beside the ZIP so the latest release switches both together.
sparkle="$out/SourcePackages/artifacts/sparkle/Sparkle/bin"
publicKey="$(plutil -extract SUPublicEDKey raw "$app/Contents/Info.plist")"
[[ "$("$sparkle/generate_keys" --account "$account" -p)" == "$publicKey" ]] || {
    echo "The Sparkle public key in Scratchpad must match the $account Keychain account." >&2
    exit 1
}
feed="$work/feed"
mkdir "$feed"
ln "$out/$name" "$feed/$name"
git show "$revision:$notes" > "$feed/${name%.zip}.md"
releaseURL="https://github.com/$repo/releases"
"$sparkle/generate_appcast" --account "$account" --maximum-deltas 0 --embed-release-notes \
    --link "$releaseURL/tag/v$version" --full-release-notes-url "$releaseURL" \
    --download-url-prefix "$releaseURL/download/v$version/" "$feed"
"$sparkle/sign_update" --account "$account" --verify "$feed/appcast.xml"
signature="$(xmllint --xpath 'string(/rss/channel/item/enclosure/@*[local-name()="edSignature"])' "$feed/appcast.xml")"
[[ -n "$signature" ]]
"$sparkle/sign_update" --account "$account" --verify "$out/$name" "$signature"
mv "$feed/appcast.xml" "$out/appcast.xml"
echo "Verified $name (build $build) from $revision in $out"

if "$publish"; then
    tag="v$version"
    git fetch origin main
    git merge-base --is-ancestor "$revision" FETCH_HEAD || { echo "Push the release commit to main first." >&2; exit 1; }
    # An existing tag must resolve to this exact revision, including on a release retry.
    if git ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null; then
        git fetch origin "refs/tags/$tag"
        [[ "$(git rev-parse 'FETCH_HEAD^{commit}')" == "$revision" ]] || { echo "$tag already points to another commit." >&2; exit 1; }
    else
        git push origin "$revision:refs/tags/$tag"
    fi
    git show "$revision:$notes" > "$work/notes.md"
    gh release create "$tag" "$out/$name" "$out/$name.sha256" "$out/appcast.xml" --repo "$repo" --verify-tag \
        --title "Scratchpad $version" --notes-file "$work/notes.md" --latest
fi
