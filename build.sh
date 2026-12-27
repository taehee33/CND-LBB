#!/bin/bash
# 테스트 → 유니버설 빌드 → 서명. 결과: build/CND+LBB.app
# RELEASE=1이면 공증에 필요한 타임스탬프를 넣는다 (release.sh가 사용)
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build && mkdir -p build
swift test
SIGN="${SIGN_ID:-Developer ID Application}"
# 앱과 위젯은 팀 ID로 시작하는 App Group 폴더에서 배터리 값을 주고받는다. 임시 서명(-)이면 팀이 없어 위젯이 값을 읽지 못한다
TEAM=""
if [[ "$SIGN" != "-" ]]; then
  TEAM="$(security find-certificate -c "$SIGN" -p | openssl x509 -noout -subject -nameopt sep_multiline | sed -n 's/^ *OU *= *//p' | head -1)"
  [[ -n "$TEAM" ]] || { echo "인증서에서 팀 ID를 읽지 못했습니다." >&2; exit 1; }
fi
GROUP="${TEAM:+$TEAM.}com.hantaehee.mouse"
info() { plutil -extract "$1" raw Resources/Info.plist; }
fill() { sed -e "s/__GROUP__/$GROUP/" -e "s/__NAME__/$(info CFBundleName)/" -e "s/__VERSION__/$(info CFBundleShortVersionString)/" -e "s/__BUILD__/$(info CFBundleVersion)/" "$1" > "$2"; }
A=build/CND+LBB.app/Contents
W=$A/PlugIns/MouseWidget.appex
mkdir -p "$A/MacOS" "$A/Library/LaunchAgents" "$A/Resources" "$W/Contents/MacOS"
cp Resources/AppIcon.icns Resources/ThirdPartyNotices.txt "$A/Resources/"
fill Resources/Info.plist "$A/Info.plist"
fill Resources/Widget-Info.plist "$W/Contents/Info.plist"
fill Resources/App.entitlements build/App.entitlements
fill Resources/Widget.entitlements build/Widget.entitlements
cp Resources/com.hantaehee.mouse.agent.plist "$A/Library/LaunchAgents/"
PIDS=()
for arch in arm64 x86_64; do
  swift build -c release --arch $arch --scratch-path .build/$arch & PIDS+=($!)
done
for p in "${PIDS[@]}"; do wait "$p"; done
bin() { echo "$(swift build -c release --arch "$2" --scratch-path ".build/$2" --show-bin-path)/$1"; }
universal() {   # 실행 파일 이름, 결과 경로
  for arch in arm64 x86_64; do
    # swift build는 SDK 버전을 최소 지원 버전(14.0)으로 적어 macOS가 옛 앱으로 취급한다. 실제 SDK 버전으로 바로잡는다
    vtool -set-build-version macos 14.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace -output "build/$1-$arch" "$(bin "$1" $arch)"
    # 이 맥의 Xcode 경로는 배포본에 필요 없다
    otool -l "build/$1-$arch" | awk '$1 == "path" && $2 ~ /Xcode/ {print $2}' | while read -r path; do
      install_name_tool -delete_rpath "$path" "build/$1-$arch"
    done
  done
  lipo -create "build/$1-arm64" "build/$1-x86_64" -output "$2"
  strip -S "$2"   # 빌드한 맥의 경로가 배포본에 남지 않게
}
universal MouseApp "$A/MacOS/MouseApp"
universal MouseWidget "$W/Contents/MacOS/MouseWidget"
STAMP=--timestamp=none; [[ "${RELEASE:-0}" == 1 ]] && STAMP=--timestamp
# 같은 인증서로 서명해야 다시 빌드해도 손쉬운 사용 권한이 유지된다. 안에 든 위젯부터 서명한다
codesign --force --options runtime $STAMP -s "$SIGN" --entitlements build/Widget.entitlements "$W"
codesign --force --options runtime $STAMP -s "$SIGN" --entitlements build/App.entitlements build/CND+LBB.app
codesign --verify --deep --strict build/CND+LBB.app && echo "완료: build/CND+LBB.app"
