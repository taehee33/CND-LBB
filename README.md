<p align="center"><img src="docs/icon.png" width="128" alt="ClickNoDrag 아이콘"></p>

# ClickNoDrag

**클릭했는데 드래그로 인식되는 문제를 바로잡는 macOS 메뉴 막대 앱**입니다 (macOS 14 이상, Apple Silicon · Intel).

마우스 버튼을 누르는 순간 마우스가 1~2px만 밀려도 클릭이 드래그로 처리될 수 있습니다. ClickNoDrag는 정한 거리보다 적게 움직인 드래그를 걸러서, 처음 누른 자리의 클릭으로 바꿔 줍니다.

<img src="docs/settings.png" width="500" alt="버튼별 기준 설정">

## 설치

1. [최신 릴리스](https://github.com/taehee33/ClickNoDrag/releases/latest)에서 `ClickNoDrag-x.y.dmg`를 받습니다.
2. DMG를 열고 `ClickNoDrag`를 `Applications` 폴더로 끌어 놓은 뒤, 그 폴더에서 엽니다.
3. 시스템 설정 ▸ 개인정보 보호 및 보안 ▸ **손쉬운 사용**에서 ClickNoDrag를 켭니다. 몇 초 안에 자동으로 시작합니다.

처음 열면 로그인 항목에 등록됩니다. 로그인할 때 켜지지 않게 하려면 설정 ▸ 일반 ▸ **로그인 시 실행**을 끄세요.

## 기능

- **버튼별 기준**: 왼쪽, 오른쪽, 휠 클릭, 뒤로, 앞으로마다 2~10px 또는 보정 안 함. 기본값은 왼쪽·오른쪽 3px, 휠 클릭·뒤로·앞으로는 보정 안 함
- **로그**: 클릭마다 결과(정상 클릭, 보정됨, 기준 넘은 짧은 이동, 드래그)와 이동 거리를 볼 수 있음. 보관 기간 설정 가능 (기본 30일)
- **자동 재실행**: 비정상 종료되면 다시 켜짐
- **업데이트 확인**: 하루 한 번 GitHub에서 새 버전 확인 (끌 수 있음)

<img src="docs/log.png" width="600" alt="클릭 로그 창 (예시 데이터)">

기준보다 짧게 일부러 드래그하면 클릭으로 처리됩니다. 기준을 넘는 드래그는 그대로 동작합니다.

## 개인정보

- 로그에는 시각, 버튼, 이동 거리, 누른 시간만 저장합니다. 클릭 위치와 사용 중인 앱은 저장하지 않습니다.
- 로그는 이 맥의 `~/Library/Application Support/ClickNoDrag/Logs`에만 있습니다. 밖으로 보내는 요청은 GitHub 업데이트 확인뿐입니다.

## 업데이트

메뉴 막대 아이콘 ▸ **종료** 후, 새 DMG의 앱으로 바꾸고 다시 엽니다. 권한과 설정은 유지됩니다.

## 삭제

1. 메뉴 막대 아이콘 ▸ 종료
2. 터미널에서 로그인 항목 등록을 해제합니다.
   ```bash
   /Applications/ClickNoDrag.app/Contents/MacOS/ClickNoDrag --unregister
   ```
3. `Applications`의 ClickNoDrag를 휴지통으로 옮깁니다.
4. 권한, 설정, 로그까지 지우려면:
   ```bash
   tccutil reset Accessibility com.hantaehee.clicknodrag
   defaults delete com.hantaehee.clicknodrag
   rm -r ~/Library/Application\ Support/ClickNoDrag
   ```

## 직접 빌드하기

Xcode가 필요합니다 (명령줄 도구만으로는 테스트가 돌지 않습니다). `SIGN_ID`에 쓸 인증서 이름을 넣습니다 (`-`는 임시 서명이라 빌드할 때마다 권한을 다시 허용해야 합니다).

```bash
SIGN_ID=- ./build.sh   # 테스트 + 빌드 → build/ClickNoDrag.app
./install.sh           # /Applications에 설치하고 실행
```
