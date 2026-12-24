#!/bin/bash
# build.sh로 만든 앱을 설치하고 다시 켠다 (설정·로그·권한 유지)
set -euo pipefail
cd "$(dirname "$0")"
APP=/Applications/ClickNoDrag.app; L=gui/$(id -u)/com.hantaehee.clicknodrag.agent
launchctl kill TERM "$L" 2>/dev/null || true
for _ in 1 2 3 4 5; do pgrep -x ClickNoDrag >/dev/null || break; sleep 0.5; done
rm -rf "$APP"; ditto build/ClickNoDrag.app "$APP"; touch "$APP"
if ! launchctl kickstart -k "$L" 2>/dev/null; then open "$APP"; fi
