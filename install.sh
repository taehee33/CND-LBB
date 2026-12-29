#!/bin/bash
# build.sh로 만든 앱을 설치하고 다시 켠다 (설정·로그·권한 유지)
set -euo pipefail
cd "$(dirname "$0")"
APP="/Applications/CND+LBB.app"; L=gui/$(id -u)/com.hantaehee.mouse.agent
codesign --verify --deep --strict build/CND+LBB.app
gone() { ! launchctl print "$L" >/dev/null 2>&1 && ! pgrep -x MouseApp >/dev/null; }

# 앱을 지우는 사이 launchd가 다시 켜려다 실패하면 자동 재실행이 보류된다(EX_CONFIG).
# 그래서 종료 신호만 보내지 않고 자동 재실행 등록부터 해제한다. 새 앱을 켜면 다시 등록된다.
if [[ -x "$APP/Contents/MacOS/MouseApp" ]]; then
  "$APP/Contents/MacOS/MouseApp" --unregister & U=$!
  for _ in {1..20}; do kill -0 $U 2>/dev/null || break; sleep 0.5; done
  kill $U 2>/dev/null || true; wait $U 2>/dev/null || true
fi
launchctl print "$L" >/dev/null 2>&1 && { launchctl bootout "$L" 2>/dev/null || true; }
pkill -x MouseApp 2>/dev/null || true      # launchd를 거치지 않고 켜진 앱
for _ in {1..20}; do gone && break; sleep 0.5; done
gone || { echo "실행 중인 앱을 끝내지 못해 설치하지 않았습니다." >&2; exit 1; }

rm -rf "$APP"; ditto build/CND+LBB.app "$APP"; touch "$APP"
open "$APP"
for _ in {1..30}; do
  launchctl print "$L" 2>/dev/null | grep -q $'^\tstate = running' && { echo "설치 완료: 앱이 켜졌고 자동 재실행도 등록됐습니다."; exit 0; }
  sleep 0.5
done
echo "설치는 끝났지만 자동 재실행 등록을 확인하지 못했습니다. 시스템 설정 > 일반 > 로그인 항목에서 앱이 켜져 있는지 확인하세요." >&2
exit 1
