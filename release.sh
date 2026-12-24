#!/bin/bash
# 배포용: 빌드 → DMG → 공증 → 스테이플. 버전은 Resources/Info.plist에서 읽는다.
# 준비(한 번만): xcrun notarytool store-credentials <프로필> --apple-id <Apple ID> --team-id <팀 ID>
#   프로필 이름은 NOTARY_PROFILE로 바꿀 수 있다 (기본 MissionGroup)
set -euo pipefail
cd "$(dirname "$0")"
RELEASE=1 ./build.sh
V=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
DMG="build/ClickNoDrag-$V.dmg"
STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
ditto build/ClickNoDrag.app "$STAGE/ClickNoDrag.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "ClickNoDrag $V" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
codesign --force --timestamp -s "${SIGN_ID:-Developer ID Application}" "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile "${NOTARY_PROFILE:-MissionGroup}" --wait
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
shasum -a 256 "$DMG"
