# CND+LBB (임시 이름)

마우스마다 배터리, 휠 방향, 클릭 보정을 한 화면에서 정하는 macOS 메뉴 막대 앱입니다. 개발 중이며 macOS 14 이상이 필요합니다.

[ClickNoDrag](https://github.com/taehee33/ClickNoDrag) 1.9의 코드에서 시작했고, [lowbluebattery](https://github.com/taehee33/lowbluebattery)의 배터리 표시와 위젯을 합쳤습니다. 두 앱과는 앱 ID, 설정, 로그가 따로입니다.

- 앱 ID: `com.hantaehee.mouse`. 이름이 바뀌어도 그대로 둡니다. 바꾸면 손쉬운 사용 권한을 다시 허용해야 합니다.
- 표시 이름: `Resources/Info.plist`의 `CFBundleName`과 스크립트의 앱 파일 이름
- 스크롤 방향: 스크롤한 마우스와 트랙패드를 등록하고 기기마다 세로·가로 방향을 정합니다. 기기를 구분하려고 비공개 API를 씁니다. 같은 수신기나 같은 모델은 한 마우스로 봅니다.
- 부드러운 스크롤: 마우스마다 켤 수 있고 기본은 꺼짐입니다. 휠 한 칸을 약 0.2초 동안 작은 움직임으로 나누며, 천천히 굴려도 한 칸에 40픽셀은 움직입니다. 보조 키를 누르고 굴릴 때와 이미 부드러운 스크롤에는 적용하지 않습니다. 거리와 시간은 `SmoothScroll.swift`에서 정합니다.
- 클릭 보정 기준: 공통 기준을 쓰거나 마우스마다 따로 정합니다. 트랙패드 클릭은 공통 기준을 씁니다.
- 배터리: 블루투스 기기는 macOS 전원 정보, 로지텍 수신기 기기는 G HUB의 로컬 WebSocket(`127.0.0.1:9010`, G HUB 실행 필요)에서 읽습니다. 둘 다 공식 문서가 없는 인터페이스입니다. 마우스와 배터리는 제품 번호나 USB 위치로 연결합니다.
- 위젯: `com.hantaehee.mouse.widget`. 앱과 App Group 폴더로 값을 주고받으며, 팀 인증서로 서명해야 값이 보입니다.
- 처음 켤 때 ClickNoDrag와 lowbluebattery에서 고른 설정을 한 번 복사합니다. 두 앱의 설정은 바꾸지 않습니다.
- 업데이트 확인: `Updater.repo`에 새 저장소를 적을 때까지 꺼져 있습니다.

클릭 보정이 겹치지 않도록 ClickNoDrag와 동시에 켜지 마세요. lowbluebattery와 함께 켜면 배터리 표시와 알림이 두 번 나옵니다.

## 빌드

Xcode가 필요합니다. `SIGN_ID`에 쓸 인증서 이름을 넣습니다 (`-`는 임시 서명이라 빌드할 때마다 권한을 다시 허용해야 합니다).

```bash
SIGN_ID=- ./build.sh   # 테스트 + 빌드 → build/CND+LBB.app
./install.sh           # /Applications에 설치하고 실행
```
