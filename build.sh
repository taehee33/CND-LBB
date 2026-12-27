#!/bin/bash
# 테스트 → 유니버설 빌드 → 서명. 결과: build/ClickNoDrag.app
# RELEASE=1이면 공증에 필요한 타임스탬프를 넣는다 (release.sh가 사용)
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build && mkdir -p build
swift test
A=build/ClickNoDrag.app/Contents
mkdir -p "$A/MacOS" "$A/Library/LaunchAgents" "$A/Resources"
cp Resources/AppIcon.icns "$A/Resources/"
cp Resources/Info.plist "$A/"
cp Resources/com.hantaehee.clicknodrag.agent.plist "$A/Library/LaunchAgents/"
PIDS=()
for arch in arm64 x86_64; do
  swift build -c release --arch $arch --scratch-path .build/$arch & PIDS+=($!)
done
for p in "${PIDS[@]}"; do wait "$p"; done
bin() { echo "$(swift build -c release --arch "$1" --scratch-path ".build/$1" --show-bin-path)/ClickNoDrag"; }
for arch in arm64 x86_64; do
  # swift build는 SDK 버전을 최소 지원 버전(14.0)으로 적어 macOS가 옛 앱으로 취급한다. 실제 SDK 버전으로 바로잡는다
  vtool -set-build-version macos 14.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace -output "build/bin-$arch" "$(bin $arch)"
  # 이 맥의 Xcode 경로는 배포본에 필요 없다
  otool -l "build/bin-$arch" | awk '$1 == "path" && $2 ~ /Xcode/ {print $2}' | while read -r path; do
    install_name_tool -delete_rpath "$path" "build/bin-$arch"
  done
done
lipo -create build/bin-arm64 build/bin-x86_64 -output "$A/MacOS/ClickNoDrag"
strip -S "$A/MacOS/ClickNoDrag"   # 빌드한 맥의 경로가 배포본에 남지 않게
STAMP=--timestamp=none; [[ "${RELEASE:-0}" == 1 ]] && STAMP=--timestamp
# 같은 인증서로 서명해야 다시 빌드해도 손쉬운 사용 권한이 유지된다
codesign --force --options runtime $STAMP -s "${SIGN_ID:-Developer ID Application}" build/ClickNoDrag.app
codesign --verify --strict build/ClickNoDrag.app && echo "완료: build/ClickNoDrag.app"
