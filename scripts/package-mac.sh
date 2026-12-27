#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# A release has voice typing (Beta) unless NEPTYPE_VOICE=0. Test the signed build before it is
# public (openspec, voice-quality).
. scripts/mac-voice.sh
neptype_voice_choose 1
neptype_voice_check_host

: "${NEPTYPE_MAC_SIGNING_IDENTITY:?Set an existing Developer ID Application signing identity}"
: "${NEPTYPE_MAC_NOTARY_PROFILE:?Set an existing notarytool Keychain profile}"
# Public half of the Sparkle EdDSA key (from Sparkle's generate_keys). Safe to
# commit; the private half stays in the login Keychain and signs each update.
neptype_sparkle_key_file="platforms/mac/sparkle-public-key.txt"
neptype_sparkle_public_key="${NEPTYPE_SPARKLE_PUBLIC_KEY:-$(tr -d '[:space:]' < "$neptype_sparkle_key_file" 2>/dev/null || true)}"
[ -n "$neptype_sparkle_public_key" ] || { echo "Add the Sparkle public key to $neptype_sparkle_key_file (see docs/MAC_UPDATES.md)." >&2; exit 1; }
neptype_feed_url="${NEPTYPE_SPARKLE_FEED_URL:-https://neptype.com/updates/mac/appcast.xml}"
neptype_version="${NEPTYPE_MAC_VERSION:-0.1.12}"
neptype_build="${NEPTYPE_MAC_BUILD:-13}"
[[ "$neptype_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Use a numeric major.minor.patch version.' >&2; exit 1; }
[[ "$neptype_build" =~ ^[0-9]+$ ]] || { echo 'Use a numeric build number.' >&2; exit 1; }
neptype_root="$PWD"
neptype_release="$neptype_root/build/releases/mac-$neptype_version"
mkdir -p "$neptype_release"
neptype_temp="${NEPTYPE_MAC_STAGE_ROOT:-$(mktemp -d "${TMPDIR:-/tmp}/neptype-mac-release.XXXXXX")}"
mkdir -p "$neptype_temp"
[ -z "$(ls -A "$neptype_temp")" ] || { echo "Release staging must be empty: $neptype_temp" >&2; exit 1; }
export MACOSX_DEPLOYMENT_TARGET=13.0
for neptype_arch in arm64 x86_64; do
    export NEPTYPE_BUILD_SCRATCH_PATH="$neptype_temp/swift-$neptype_arch"
    export NEPTYPE_INPUT_BUILD_SCRATCH_PATH="$neptype_temp/input-$neptype_arch"
    bash scripts/build.sh --triple "$neptype_arch-apple-macosx13.0" --disable-sandbox
    cp "$neptype_root/build/NepType.app/Contents/MacOS/NepType" "$neptype_release/NepType-$neptype_arch"
    cp "$neptype_root/build/NepType Input.app/Contents/MacOS/NepTypeInput" "$neptype_release/NepTypeInput-$neptype_arch"
done
if [ "$NEPTYPE_VOICE" = 1 ]; then
    python3 scripts/check-voice-library.py apple macosx
    # What voice typing adds, against the same input method without it.
    for neptype_arch in arm64 x86_64; do
        neptype_plain=(-c release --product NepTypeInput --triple "$neptype_arch-apple-macosx13.0" --disable-sandbox --scratch-path "$neptype_temp/plain-$neptype_arch")
        export NEPTYPE_RUST_LIBRARY="$neptype_root/build/rust-apple/macosx/libneptype_engine.a"
        NEPTYPE_VOICE=0 swift build "${neptype_plain[@]}"
        cp "$(NEPTYPE_VOICE=0 swift build "${neptype_plain[@]}" --show-bin-path)/NepTypeInput" "$neptype_temp/plain-input-$neptype_arch"
        cp "$neptype_release/NepTypeInput-$neptype_arch" "$neptype_temp/voice-input-$neptype_arch"
        xcrun strip -x "$neptype_temp/plain-input-$neptype_arch" "$neptype_temp/voice-input-$neptype_arch"
        neptype_runtime=()
        [ "$neptype_arch" = arm64 ] || neptype_runtime=(--runtime build/voice-runtime/x86_64-apple-darwin/libcactus.dylib)
        python3 scripts/check-mac-bundle.py size --arch "$neptype_arch" --with "$neptype_temp/voice-input-$neptype_arch" \
            --without "$neptype_temp/plain-input-$neptype_arch" ${neptype_runtime[@]+"${neptype_runtime[@]}"}
    done
fi
# Fail before notarizing if this Mac cannot sign updates for the shipped key.
neptype_sparkle_bin="$neptype_temp/swift-arm64/artifacts/sparkle/Sparkle/bin"
neptype_keychain_key="$("$neptype_sparkle_bin/generate_keys" -p 2>/dev/null || true)"
[ "$neptype_keychain_key" = "$neptype_sparkle_public_key" ] || { echo 'The Sparkle private key in this Keychain does not match the committed public key; existing users could not install this update. See docs/MAC_UPDATES.md.' >&2; exit 1; }
neptype_app="$neptype_temp/NepType.app"
ditto --noextattr --norsrc "$neptype_root/build/NepType.app" "$neptype_app"
neptype_binary="$neptype_app/Contents/MacOS/NepType"
xcrun lipo -create "$neptype_release/NepType-arm64" "$neptype_release/NepType-x86_64" -output "$neptype_binary"
neptype_input="$neptype_app/Contents/Resources/Input Methods/NepType Input.app"
neptype_input_binary="$neptype_input/Contents/MacOS/NepTypeInput"
xcrun lipo -create "$neptype_release/NepTypeInput-arm64" "$neptype_release/NepTypeInput-x86_64" -output "$neptype_input_binary"
python3 - "$neptype_binary" "$neptype_input_binary" <<'PY'
import re,subprocess,sys
for binary in sys.argv[1:]:
    architectures=subprocess.check_output(['xcrun','lipo','-archs',binary],text=True).split()
    if set(architectures) != {'arm64','x86_64'}:
        raise SystemExit('Unexpected app architectures: '+str(architectures))
    for arch in ['arm64','x86_64']:
        result=subprocess.check_output(['xcrun','vtool','-arch',arch,'-show-build',binary],text=True)
        minimum=re.search(r'minos\s+(\d+)\.(\d+)',result)
        if not minimum or tuple(map(int,minimum.groups())) > (13,0):
            raise SystemExit('Unexpected macOS minimum for '+arch+': '+result)
        print(arch+' minimum macOS: '+'.'.join(minimum.groups()))
PY
xcrun strip -x "$neptype_binary"
xcrun strip -x "$neptype_input_binary"
plutil -replace CFBundleIdentifier -string com.neptype.mac "$neptype_app/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$neptype_version" "$neptype_app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$neptype_build" "$neptype_app/Contents/Info.plist"
plutil -replace SUFeedURL -string "$neptype_feed_url" "$neptype_app/Contents/Info.plist"
plutil -replace SUPublicEDKey -string "$neptype_sparkle_public_key" "$neptype_app/Contents/Info.plist"
plutil -replace SUEnableAutomaticChecks -bool YES "$neptype_app/Contents/Info.plist"
plutil -replace SUScheduledCheckInterval -integer 86400 "$neptype_app/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$neptype_version" "$neptype_input/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$neptype_build" "$neptype_input/Contents/Info.plist"
neptype_input_signing=()
if [ "$NEPTYPE_VOICE" = 1 ]; then
    plutil -replace NepTypeAppIdentifier -string com.neptype.mac "$neptype_input/Contents/Info.plist"
    neptype_input_signing=(--entitlements platforms/mac/NepTypeInput.entitlements)
fi
for attribute in com.apple.FinderInfo com.apple.ResourceFork; do
    xattr -dr "$attribute" "$neptype_app" 2>/dev/null || true
done
# Nested code first. The entitlement is for the input method only.
neptype_input_runtime="$neptype_input/Contents/Frameworks/libcactus.dylib"
[ ! -f "$neptype_input_runtime" ] || codesign --force --options runtime --timestamp --sign "$NEPTYPE_MAC_SIGNING_IDENTITY" "$neptype_input_runtime"
codesign --force --options runtime --timestamp ${neptype_input_signing[@]+"${neptype_input_signing[@]}"} --sign "$NEPTYPE_MAC_SIGNING_IDENTITY" "$neptype_input"
codesign --verify --deep --strict "$neptype_input"
neptype_voice_model=$(python3 scripts/check-mac-bundle.py bundle "$neptype_app" --voice "$NEPTYPE_VOICE" $([ "$NEPTYPE_VOICE" = 0 ] || echo --release))
# The input source can be copied out independently, so it carries its own ticket.
ditto -c -k --keepParent "$neptype_input" "$neptype_release/notarize-input.zip"
xcrun notarytool submit "$neptype_release/notarize-input.zip" --keychain-profile "$NEPTYPE_MAC_NOTARY_PROFILE" --wait --output-format json > "$neptype_release/notarization-input.json"
python3 - "$neptype_release/notarization-input.json" <<'PY_CHECK'
import json,sys
result=json.load(open(sys.argv[1]))
assert result.get('status') == 'Accepted', result
print('Input source notarization accepted:',result['id'])
PY_CHECK
xcrun stapler staple "$neptype_input"
xcrun stapler validate "$neptype_input"
# Sign Sparkle's nested helpers inside-out, as Sparkle's documentation asks,
# so the whole app notarizes under one Developer ID.
neptype_sparkle="$neptype_app/Contents/Frameworks/Sparkle.framework"
[ -d "$neptype_sparkle" ] || { echo 'Sparkle.framework is missing from the app.' >&2; exit 1; }
codesign --force --options runtime --timestamp --sign "$NEPTYPE_MAC_SIGNING_IDENTITY" "$neptype_sparkle/Versions/B/XPCServices/Installer.xpc"
codesign --force --options runtime --timestamp --preserve-metadata=entitlements --sign "$NEPTYPE_MAC_SIGNING_IDENTITY" "$neptype_sparkle/Versions/B/XPCServices/Downloader.xpc"
codesign --force --options runtime --timestamp --sign "$NEPTYPE_MAC_SIGNING_IDENTITY" "$neptype_sparkle/Versions/B/Autoupdate"
codesign --force --options runtime --timestamp --sign "$NEPTYPE_MAC_SIGNING_IDENTITY" "$neptype_sparkle/Versions/B/Updater.app"
codesign --force --options runtime --timestamp --sign "$NEPTYPE_MAC_SIGNING_IDENTITY" "$neptype_sparkle"
codesign --force --options runtime --timestamp --sign "$NEPTYPE_MAC_SIGNING_IDENTITY" "$neptype_app"
codesign --verify --deep --strict --verbose=2 "$neptype_app"

# Staple the app before packaging, so the copied app also carries its ticket.
ditto -c -k --keepParent "$neptype_app" "$neptype_release/notarize-app.zip"
xcrun notarytool submit "$neptype_release/notarize-app.zip" --keychain-profile "$NEPTYPE_MAC_NOTARY_PROFILE" --wait --output-format json > "$neptype_release/notarization-app.json"
python3 - "$neptype_release/notarization-app.json" <<'PY'
import json,sys
result=json.load(open(sys.argv[1]))
if result.get('status') != 'Accepted':
    raise SystemExit('App notarization was not accepted; inspect the saved submission result.')
print('App notarization accepted:',result['id'])
PY
xcrun stapler staple "$neptype_app"
xcrun stapler validate "$neptype_app"
spctl --assess --type execute --verbose=2 "$neptype_app"

neptype_stage=$(mktemp -d "$neptype_temp/dmg-stage.XXXXXX")
trap 'rm -rf "$neptype_stage"' EXIT
ditto "$neptype_app" "$neptype_stage/NepType.app"
ln -s /Applications "$neptype_stage/Applications"
neptype_dmg="$neptype_release/NepType-$neptype_version-macos-universal.dmg"
# LZMA (ULMO, macOS 10.15+) shrinks the dictionary pack far more than zlib (UDZO):
# about 116 MB instead of 162 MB for the whole DMG.
hdiutil create -volname NepType -fs HFS+ -format ULMO -srcfolder "$neptype_stage" -ov "$neptype_dmg"
codesign --force --timestamp --sign "$NEPTYPE_MAC_SIGNING_IDENTITY" "$neptype_dmg"
xcrun notarytool submit "$neptype_dmg" --keychain-profile "$NEPTYPE_MAC_NOTARY_PROFILE" --wait --output-format json > "$neptype_release/notarization-dmg.json"
python3 - "$neptype_release/notarization-dmg.json" <<'PY'
import json,sys
result=json.load(open(sys.argv[1]))
if result.get('status') != 'Accepted':
    raise SystemExit('DMG notarization was not accepted; inspect the saved submission result.')
print('DMG notarization accepted:',result['id'])
PY
xcrun stapler staple "$neptype_dmg"
xcrun stapler validate "$neptype_dmg"
codesign --verify --strict --verbose=2 "$neptype_dmg"
spctl --assess --type open --context context:primary-signature --verbose=2 "$neptype_dmg"
hdiutil verify "$neptype_dmg"
# Sign the final DMG bytes for Sparkle; the feed carries this signature.
neptype_ed_signature="$("$neptype_sparkle_bin/sign_update" -p "$neptype_dmg")"
"$neptype_sparkle_bin/sign_update" --verify "$neptype_dmg" "$neptype_ed_signature"
python3 - "$neptype_dmg" "$neptype_version" "$neptype_build" "$neptype_ed_signature" "$NEPTYPE_VOICE" "$neptype_voice_model" <<'PY'
import datetime,hashlib,json,pathlib,subprocess,sys
p=pathlib.Path(sys.argv[1])
manifest={'version':sys.argv[2],'build':sys.argv[3],'edSignature':sys.argv[4],'bundleId':'com.neptype.mac','file':p.name,'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'architectures':['arm64','x86_64'],'minimumMacOS':'13.0','voiceTyping':sys.argv[5]=='1','sourceCommit':subprocess.check_output(['git','rev-parse','HEAD'],text=True).strip(),'verifiedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'inputSourceNotarization':json.loads((p.parent/'notarization-input.json').read_text()),'appNotarization':json.loads((p.parent/'notarization-app.json').read_text()),'dmgNotarization':json.loads((p.parent/'notarization-dmg.json').read_text())}
if manifest['voiceTyping']: manifest['voiceModel']=sys.argv[6]
(p.parent/'release.json').write_text(json.dumps(manifest,indent=2)+'\n')
(p.parent/(p.name+'.sha256')).write_text(manifest['sha256']+'  '+p.name+'\n')
print('Verified release:',p)
print('SHA-256:',manifest['sha256'])
PY
