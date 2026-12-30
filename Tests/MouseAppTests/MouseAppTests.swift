import BatteryCore
import XCTest
import CoreGraphics
@testable import MouseApp

final class MouseAppTests: XCTestCase {
    private let o = CGPoint(x: 100, y: 100)
    private func at(_ dx: Double) -> CGPoint { CGPoint(x: 100 + dx, y: 100) }
    private func check(_ ok: Bool, _ name: String, line: UInt = #line) { XCTAssertTrue(ok, name, line: line) }

    func testClickFilter() throws {
        var f = ClickFilter()
        f.down(button: 0, at: o, time: 0, threshold: 3)
        check(f.up(button: 0, at: o, time: 0.1)?.kind == .click, "움직임 없는 클릭은 그대로")
        f.down(button: 0, at: o, time: 0, threshold: 3)
        check(f.shouldDropDrag(button: 0, at: at(1.5)), "1.5px 드래그는 버림")
        let fixed = f.up(button: 0, at: at(1.5), time: 0.1)
        check(fixed?.kind == .corrected && fixed?.start == o && fixed?.distance == 1.5, "누른 위치에서 뗀 클릭으로 보정")
        f.down(button: 0, at: o, time: 0, threshold: 3)
        check(f.shouldDropDrag(button: 0, at: at(2)), "드래그 시작 2px는 버림")
        check(!f.shouldDropDrag(button: 0, at: at(40)), "40px는 통과")
        check(!f.shouldDropDrag(button: 0, at: at(1)), "되돌아와도 계속 드래그")
        check(f.up(button: 0, at: at(1), time: 1)?.kind == .drag, "실제 드래그는 보정 안 함")
        f.down(button: 0, at: o, time: 0, threshold: 3)
        check(!f.shouldDropDrag(button: 0, at: at(3)), "정확히 3px는 통과")
        check(f.up(button: 0, at: at(4.7), time: 0.1)?.kind == .missed, "4.7px 짧은 이동은 놓침으로 집계")
        f.down(button: 0, at: o, time: 0, threshold: 0)
        check(!f.shouldDropDrag(button: 0, at: at(1)) && f.up(button: 0, at: at(1), time: 0.1) == nil, "꺼짐이면 손대지 않음")
        f.down(button: 0, at: o, time: 0, threshold: 3); f.down(button: 3, at: o, time: 0, threshold: 3)
        _ = f.shouldDropDrag(button: 3, at: at(50))
        check(f.shouldDropDrag(button: 0, at: at(1)), "버튼끼리 섞이지 않음")
        f.reset()
        check(f.up(button: 0, at: at(1), time: 0.1) == nil, "초기화 뒤 up은 그대로")

        f.down(button: 0, at: o, time: 0, threshold: 3); f.down(button: 3, at: o, time: 0, threshold: 8)
        check(!f.shouldDropDrag(button: 0, at: at(7)) && f.shouldDropDrag(button: 3, at: at(7)), "7px: 왼쪽(3)은 통과, 뒤로(8)는 보정")
    }

    func testButtonThresholds() throws {
        let suite = "mouseapp-test-\(getpid())"
        let ud = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let st = Settings(defaults: ud)
        check(st.thresholds == [3, 3, 0, 0, 0, 3], "기본값: 휠 클릭·뒤로·앞으로는 보정 안 함, 나머지는 3px")
        check(st.notLoggedNote?.contains("휠 클릭, 뒤로, 앞으로") == true, "로그에 안 남는 버튼 안내")
        var notified = 0; st.onChange = { notified += 1 }
        st.thresholds[3] = 8
        check(notified == 1 && Settings(defaults: ud).thresholds == [3, 3, 0, 8, 0, 3], "버튼 하나만 바꿔 저장")
        check(Settings.slot(0) == 0 && Settings.slot(4) == 4 && Settings.slot(9) == 5, "5번부터는 그 밖의 버튼")
    }

    private func scroll(_ v: Int32, _ h: Int32, unit: CGScrollEventUnit = .line) -> CGEvent {
        CGEvent(scrollWheelEvent2Source: nil, units: unit, wheelCount: 2, wheel1: v, wheel2: h, wheel3: 0)!
    }
    /// 세로 줄·고정소수·점, 가로 줄·고정소수·점
    private func values(_ e: CGEvent) -> [Double] {
        let fields: [CGEventField] = [.scrollWheelEventDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventPointDeltaAxis1,
                                      .scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventPointDeltaAxis2]
        return fields.map { e.getDoubleValueField($0) }
    }

    func testWheelReverse() throws {
        for unit in [CGScrollEventUnit.line, .pixel] {
            let before = values(scroll(3, -2, unit: unit))
            check(before[2] != 0 && before[5] != 0, "시험할 스크롤 값이 있음")
            for (v, h) in [(true, false), (false, true), (true, true), (false, false)] {
                let e = scroll(3, -2, unit: unit)
                WheelSource.reverse(e, vertical: v, horizontal: h)
                let want = before.enumerated().map { ($0.offset < 3 ? v : h) ? -$0.element : $0.element }
                check(values(e) == want, "세로 \(v), 가로 \(h): 고른 방향의 부호만 바뀌고 크기는 그대로. \(before) → \(values(e))")
            }
        }
    }

    func testSmoothScroll() throws {
        func run(_ s: inout SmoothScroll, dt: Double = SmoothScroll.interval) -> [Int32] {
            var out: [Int32] = []
            while s.isMoving && out.count < 1000 { out.append(s.step(dt).y) }
            return out
        }
        for dt in [1.0 / 120, 1.0 / 60, 0.013] {
            for lines in [1.0, -1.0, 3.3, -12.6] {
                var s = SmoothScroll(); s.add(x: 0, y: lines)
                let moves = run(&s, dt: dt)
                check(abs(Double(moves.reduce(0, +)) - lines * SmoothScroll.pixelsPerLine) <= 1, "나눠도 전체 거리는 그대로: \(lines)줄")
                check(moves.count > 5 && Double(moves.count) * dt < 1, "여러 번에 나눠 1초 안에 끝남")
                check(moves.allSatisfy { Double($0) * lines >= 0 }, "거꾸로 튀지 않음")
            }
        }
        var s = SmoothScroll(); s.add(x: 0, y: 0.1)
        check(run(&s).reduce(0, +) == 40, "천천히 굴려도 한 줄은 움직임")
        s.add(x: 0, y: 5); _ = s.step(0.01); s.add(x: 0, y: -1)
        check(run(&s).reduce(0, +) == -40, "반대로 굴리면 남은 이동을 버림")
        s.add(x: 2, y: 0); s.reset()
        check(!s.isMoving && s.step(0.01) == (0, 0), "멈추면 더 움직이지 않음")

        let wheel = scroll(1, 0)
        check(SmoothScroll.lines(of: wheel)?.y == 1, "일반 휠은 나눔")
        wheel.flags = .maskCommand
        check(SmoothScroll.lines(of: wheel) == nil, "보조 키를 누르면 그대로")
        check(SmoothScroll.lines(of: scroll(5, 0, unit: .pixel)) == nil, "이미 부드러운 이벤트는 그대로")
        let made = SmoothScroll.event(x: 0, y: -7)!
        check(made.getIntegerValueField(.eventSourceUserData) == SmoothScroll.mark && values(made)[2] == -7, "만든 이벤트에 표시와 픽셀 값이 있음")
    }

    func testWheelDevice() throws {
        let dex = WheelSource.mouse(vendor: 0x46d, product: 0xc54d, name: "USB Receiver", acceleration: "HIDMouseAcceleration")
        check(dex == Mouse(id: "046d:c54d", product: "USB Receiver"), "수신기로 연결한 마우스는 등록하고 방향은 그대로")
        check(WheelSource.mouse(vendor: 0x4c, product: 0x324, name: "태희의 Magic Trackpad", acceleration: nil)
              == Mouse(id: "004c:0324", product: "태희의 Magic Trackpad", trackpad: true), "이름으로 트랙패드 구분")
        check(WheelSource.mouse(vendor: 0x4c, product: 0x324, name: "내 패드", acceleration: "HIDTrackpadAcceleration")?.isTrackpad == true, "이름을 바꾼 트랙패드도 구분")
        check(WheelSource.mouse(vendor: 0, product: 0, name: "Apple Internal Keyboard / Trackpad", acceleration: "HIDTrackpadAcceleration") == .builtInTrackpad, "내장 트랙패드 등록")
        check(WheelSource.mouse(vendor: 0, product: 0, name: "Apple Internal Keyboard", acceleration: nil) == nil, "그 밖의 내장 기기 제외")
    }

    func testMice() throws {
        let suite = "mouseapp-mice-\(getpid())"
        let ud = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let st = Settings(defaults: ud)
        check(st.mice.isEmpty, "처음에는 등록된 마우스가 없음")
        st.register(Mouse(id: "a", product: "USB Receiver")); st.register(Mouse(id: "b", product: "MX"))
        st.mice[0].reverseVertical = true
        st.rename("a", to: "  DEX2 ")
        st.register(Mouse(id: "a", product: "USB Receiver"))
        let saved = Settings(defaults: ud).mice
        check(saved.count == 2 && saved[0].displayName(nil) == "DEX2" && saved[0].reverseVertical && !saved[0].reverseHorizontal, "다시 굴려도 이름과 방향이 유지되고 저장됨")
        check(!saved[1].reverseVertical, "다른 마우스에는 영향 없음")
        st.rename("a", to: " ")
        check(st.mice[0].displayName(nil) == "USB Receiver", "이름을 비우면 원래 이름")
    }

    func testOwnThresholds() throws {
        let common = [3, 3, 0, 0, 0, 3]
        var dex = Mouse(id: "a", product: "DEX")
        func t(_ slot: Int, _ m: Mouse?, _ c: [Int]) -> Int { Mouse.threshold(slot: slot, common: c, mouse: m) }
        check(t(0, dex, common) == 3 && t(0, nil, common) == 3, "따로 정하지 않았거나 모르는 기기는 공통 기준")
        dex.thresholds = [6, 0, 2, 0, 0, 3]
        check(t(0, dex, common) == 6 && t(1, dex, common) == 0 && t(2, dex, common) == 2, "따로 정한 마우스는 자기 기준")
        check(t(0, Mouse(id: "b", product: "MX"), common) == 3, "다른 마우스에는 영향 없음")
        check(t(0, dex, []) == 0, "클릭 보정을 끄면 따로 정한 기준도 꺼짐")
        dex.thresholds = [6]
        check(t(5, dex, common) == 3, "개수가 맞지 않으면 공통 기준")

        let saved = Data(#"[{"id":"046d:c54d","product":"USB Receiver","name":"DEX2","reverseVertical":true,"reverseHorizontal":false}]"#.utf8)
        let old = try JSONDecoder().decode([Mouse].self, from: saved)[0]
        check(old.reverseVertical && old.name == "DEX2" && !old.isTrackpad && old.thresholds == nil && old.smooth == nil, "이전 버전에서 저장한 목록도 읽음")

        let suite = "mouseapp-own-\(getpid())"
        let ud = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let st = Settings(defaults: ud)
        st.register(old); st.register(.builtInTrackpad)
        st.mice[0].thresholds = [6, 3, 0, 0, 0, 3]; st.mice[1].reverseVertical = true
        let again = Settings(defaults: ud)
        check(again.mice == st.mice && again.thresholds == common, "마우스별 기준과 트랙패드 방향이 저장되고 공통 기준은 그대로")
    }

    func testQuitTitle() throws {
        check(LoginLaunch.quitTitle(launchAtLogin: true, registered: true) == "종료 (다음 로그인 때 다시 켜짐)", "로그인 때 켜지면 안내")
        for (on, registered) in [(true, false), (false, true), (false, false)] {
            check(LoginLaunch.quitTitle(launchAtLogin: on, registered: registered) == "종료", "로그인 때 켜지지 않으면 안내 없음")
        }
    }

    func testMouseBattery() throws {
        let dex = Device(id: "1133-16568", name: "PRO X SUPERLIGHT 2 DEX", kind: .mouse, percent: 82, connection: "LIGHTSPEED", location: 0x143000)
        let s = Snapshot(devices: [dex], lowThreshold: 25, updatedAt: .now)
        var m = Mouse(id: "046d:c54d", product: "USB Receiver")
        let found = m.battery(in: s) { v, p in v == 0x46d && p == 0xc54d ? 0x143000 : nil }
        check(found == dex, "수신기 위치로 배터리를 찾음")
        check(m.battery(in: s) { _, _ in nil } == nil, "수신기가 빠지면 연결하지 않음")
        check(m.displayName(found) == "PRO X SUPERLIGHT 2 DEX" && m.displayName(nil) == "USB Receiver", "배터리에서 알아낸 제품 이름 사용")
        m.name = "DEX2"
        check(m.displayName(found) == "DEX2", "직접 붙인 이름이 먼저")
    }

    @MainActor func testBatterySettingsImport() throws {
        let suite = "mouseapp-battery-\(getpid())"
        let ud = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        ud.set(true, forKey: "importedClickNoDrag")   // 이미 쓰던 새 앱에서도 배터리 설정은 따로 복사
        let look = try JSONEncoder().encode(["1133-16568": DeviceAppearance(tint: .purple)])
        let old: [String: Any] = ["lowThreshold": 30, "mediumThreshold": 70, "fullThreshold": 95, "barStyle": "icon", "alertsEnabled": false,
                                  "hiddenDevices": ["k"], "appearances": look, "alertPolicy": Data([1])]
        SettingsImport.lowbluebattery.runOnce(into: ud, from: old)
        let dex = Device(id: "1133-16568", name: "DEX", kind: .mouse, percent: 60, connection: "")
        let key = Device(id: "k", name: "K", kind: .keyboard, percent: 60, connection: "")
        let m = BatteryModel(defaults: ud, saved: Snapshot(devices: [dex, key], lowThreshold: 1, updatedAt: .now))
        check(m.lowThreshold == 30 && m.mediumThreshold == 70 && m.fullThreshold == 95 && m.barStyle == .icon && !m.alertsEnabled, "기준과 표시 방식을 복사")
        check(m.snapshot.devices.map(\.id) == ["1133-16568"] && m.snapshot.devices[0].appearance?.tint == .purple, "숨긴 기기와 아이콘 색을 복사")
        check(ud.object(forKey: "alertPolicy") == nil, "보낸 알림 기록은 복사하지 않음")
        check(m.refreshMinutes == 1, "확인 간격은 1분으로 시작")
        m.refreshMinutes = 15
        check(BatteryModel(defaults: ud, saved: m.snapshot).refreshMinutes == 15, "확인 간격 저장")
        ud.set(0, forKey: "refreshMinutes")
        check(BatteryModel(defaults: ud, saved: m.snapshot).refreshMinutes == 1, "잘못된 간격은 1분으로")
        ud.set(20, forKey: "lowThreshold")
        SettingsImport.lowbluebattery.runOnce(into: ud, from: old)
        check(ud.integer(forKey: "lowThreshold") == 20, "두 번째부터는 복사하지 않음")
    }

    func testSettingsImport() throws {
        let suite = "mouseapp-import-\(getpid())"
        let ud = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let old: [String: Any] = ["thresholds": [4, 3, 0, 0, 0, 3], "retentionDays": 90, "showInDock": true, "corrected": 172, "lastSession": "A"]
        SettingsImport.clickNoDrag.runOnce(into: ud, from: old)
        let st = Settings(defaults: ud)
        check(st.thresholds == [4, 3, 0, 0, 0, 3] && st.showInDock && st.retentionDays == 90, "ClickNoDrag에서 고른 설정을 복사")
        check(st.enabled && st.logging, "ClickNoDrag에 없는 값은 기본값")
        check(ud.object(forKey: "corrected") == nil && ud.object(forKey: "lastSession") == nil, "횟수와 실행 상태는 복사하지 않음")
        st.thresholds[0] = 6
        SettingsImport.clickNoDrag.runOnce(into: ud, from: old)
        check(Settings(defaults: ud).thresholds[0] == 6, "두 번째부터는 복사하지 않아 새 앱에서 바꾼 값이 유지됨")

        let fresh = suite + "-fresh"
        let none = UserDefaults(suiteName: fresh)!
        defer { UserDefaults.standard.removePersistentDomain(forName: fresh) }
        SettingsImport.clickNoDrag.runOnce(into: none, from: nil)
        check(Settings(defaults: none).thresholds == Settings.defaultThresholds, "ClickNoDrag가 없으면 기본값")
    }

    func testLaunchAtLogin() throws {
        let suite = "mouseapp-test-\(getpid())"
        let ud = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let later = Date().addingTimeInterval(3600)
        check(!LoginLaunch.shouldRun(ud, launchAtLogin: false, session: "A"), "꺼짐: 로그인 때문에 켜지면 끝냄")
        LoginLaunch.markManual(ud)
        check(LoginLaunch.shouldRun(ud, launchAtLogin: false, session: "A"), "꺼짐: 직접 열면 실행")
        check(LoginLaunch.shouldRun(ud, launchAtLogin: false, session: "A", now: later), "꺼짐: 같은 세션의 재실행은 유지")
        check(!LoginLaunch.shouldRun(ud, launchAtLogin: false, session: "B", now: later), "꺼짐: 다음 로그인 때는 끝냄")
        check(LoginLaunch.shouldRun(ud, launchAtLogin: true, session: "B", now: later), "켜짐: 로그인 때 실행")
        check(LoginLaunch.currentSession() == LoginLaunch.currentSession() && LoginLaunch.currentSession().count > 30, "세션 값이 안정적")
    }

    func testUpdater() throws {
        check(Updater.isNewer("1.10", than: "1.9") && Updater.isNewer("2.0", than: "1.99.9") && !Updater.isNewer("1.7", than: "1.7.0") && !Updater.isNewer("1.6", than: "1.7"), "버전을 숫자로 비교")
        let json = Data(#"{"tag_name":"v1.8","html_url":"https://example.com/x","body":null,"draft":false,"prerelease":false}"#.utf8)
        let rel = try? Updater.parse(status: 200, data: json)
        check(rel?.version == "1.8" && rel?.page == Updater.releasesURL, "릴리스 해석, 다른 주소는 열지 않음")
        check((try? Updater.parse(status: 404, data: Data())) == .some(nil), "저장소·릴리스가 없으면 오류가 아니라 없음")
        check((try? Updater.parse(status: 500, data: json)) == nil, "서버 오류는 실패로 처리")
    }

    func testLaunchHandOff() {
        check(LoginLaunch.run("/usr/bin/true", [], timeout: 5), "성공한 명령")
        check(!LoginLaunch.run("/usr/bin/false", [], timeout: 5) && !LoginLaunch.run("/없는/명령", [], timeout: 5), "실패한 명령")
        let start = Date()
        check(!LoginLaunch.run("/bin/sleep", ["30"], timeout: 0.3) && Date().timeIntervalSince(start) < 5, "끝나지 않는 명령은 기다리지 않음")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mouseapp-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let lock = dir.appendingPathComponent("running.lock")
        check(LoginLaunch.claim(lock) && !LoginLaunch.claim(lock), "앱 하나만 동작")
    }

    func testLog() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mouseapp-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let log = LogStore(directory: dir)
        let now = Date()
        func ago(_ d: Int) -> Date { Calendar.current.date(byAdding: .day, value: -d, to: now)! }
        let hit = ClickFilter.Outcome(kind: .corrected, start: o, distance: 1.5, duration: 0.097)
        check(log.measuredBytesPerDay(now: now) == nil && log.days().isEmpty, "빈 로그")
        for d in [40, 30, 29, 6, 1, 0] { log.append(button: 0, outcome: hit, date: ago(d)) }
        log.append(button: 3, outcome: hit, date: now)
        let e = log.entries(day: LogStore.day(now))
        check(e.count == 2 && e[0].button == 3 && e[1].kind == .corrected && e[1].distance == 1.5 && e[1].milliseconds == 97, "저장한 로그를 최신순으로 읽음")
        let row = log.size(day: LogStore.day(ago(1)))
        check(log.measuredBytesPerDay(now: now) == row && log.totalSize == row * 7, "하루 평균은 오늘을 빼고, 전체 용량은 모두 합산")
        check(log.expired(keep: 0, now: now).isEmpty, "계속 보관이면 지울 것 없음")
        check(log.expired(keep: 30, now: now) == [30, 40].map { LogStore.day(ago($0)) }, "30일 보관이면 오늘 포함 30일을 남김")
        try! Data("x".utf8).write(to: dir.appendingPathComponent("메모.csv"))
        log.prune(keep: 7, now: now)
        check(log.days() == [0, 1, 6].map { LogStore.day(ago($0)) }, "7일 보관 정리")
        log.removeAll(); log.append(button: 0, outcome: hit, date: now)
        check(log.entries(day: LogStore.day(now)).count == 1, "모두 지운 뒤에도 이어서 기록")
        check(FileManager.default.fileExists(atPath: dir.appendingPathComponent("메모.csv").path), "로그가 아닌 파일은 지우지 않음")
    }
}
