import Cocoa

/// 마우스 버튼과 스크롤 이벤트를 가로채 클릭 보정과 기기별 스크롤 방향을 적용한다. 전용 스레드에서 돌아 메뉴·UI가 클릭을 늦추지 않는다.
final class EventTap {
    private let lock = NSLock()
    private var _thresholds: [Int] = []
    /// 버튼별 공통 기준(Settings.slot 순서). 비어 있으면 보정 꺼짐
    var thresholds: [Int] {
        get { lock.withLock { _thresholds } }
        set { lock.withLock { _thresholds = newValue } }
    }
    private var _mice: [String: Mouse] = [:]
    /// 등록된 기기(Mouse.id → 스크롤 방향, 따로 정한 클릭 기준)
    var mice: [String: Mouse] {
        get { lock.withLock { _mice } }
        set { lock.withLock { _mice = newValue } }
    }
    var onResult: ((Int64, ClickFilter.Outcome) -> Void)?   // 메인 스레드에서 호출
    var onWheel: ((Mouse) -> Void)?                         // 스크롤한 기기가 바뀔 때만 메인 스레드에서 호출

    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var runLoop: CFRunLoop?
    // 아래는 탭 스레드에서만 사용
    private var filter = ClickFilter()
    private var senders: [UInt64: Mouse?] = [:]       // 기기 조회 결과. 알 수 없는 기기는 nil로 기억한다
    private var lastWheel: String?
    private var smooth = SmoothScroll()
    private var smoothTimer: CFRunLoopTimer?
    private var smoothTime = 0.0

    var isActive: Bool { port.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func start() -> Bool {
        if let port {
            if !CGEvent.tapIsEnabled(tap: port) { CGEvent.tapEnable(tap: port, enable: true) }
            return isActive
        }
        let types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged,
                                    .rightMouseDown, .rightMouseUp, .rightMouseDragged,
                                    .otherMouseDown, .otherMouseUp, .otherMouseDragged,
                                    .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, info in
                Unmanaged<EventTap>.fromOpaque(info!).takeUnretainedValue().handle(type, event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return false }
        self.port = port
        self.source = source
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            self?.filter.reset()
            self?.stopSmooth()
            self?.runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            ready.signal()
            CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return isActive
    }

    /// 권한이 꺼지면 바로 떼어 낸다. 남겨 두면 마우스 입력이 막힐 수 있다.
    func stop() {
        guard let port else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        CFMachPortInvalidate(port)
        if let runLoop { CFRunLoopStop(runLoop) }
        self.port = nil; source = nil; runLoop = nil
    }

    private func threshold(for button: Int64, _ event: CGEvent) -> Double {
        let common = thresholds
        guard !common.isEmpty else { return 0 }
        let mouse = device(of: event).flatMap { mice[$0.id] }
        return Double(Mouse.threshold(slot: Settings.slot(button), common: common, mouse: mouse))
    }

    private func device(of event: CGEvent) -> Mouse? {
        guard let sender = WheelSource.senderID(of: event) else { return nil }
        if let known = senders[sender] { return known }
        let found = WheelSource.mouse(senderID: sender)
        senders[sender] = .some(found)
        return found
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        let button = event.getIntegerValueField(.mouseEventButtonNumber)
        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            filter.reset()
            stopSmooth()
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            stopSmooth()
            filter.down(button: button, at: event.location, time: now, threshold: threshold(for: button, event))
        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if filter.shouldDropDrag(button: button, at: event.location) { return nil }
        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            guard let outcome = filter.up(button: button, at: event.location, time: now) else { break }
            if outcome.kind == .corrected { event.location = outcome.start }
            DispatchQueue.main.async { self.onResult?(button, outcome) }
        case .scrollWheel: if wheel(event) { return nil }
        default: break
        }
        return pass
    }

    /// 부드러운 스크롤로 바꿔 보낼 것이라 원래 이벤트를 버려야 하면 true
    private func wheel(_ event: CGEvent) -> Bool {
        if event.getIntegerValueField(.eventSourceUserData) == SmoothScroll.mark { return false }
        guard let found = device(of: event) else { return false }
        let saved = mice[found.id]
        if let saved, saved.reverseVertical || saved.reverseHorizontal {
            WheelSource.reverse(event, vertical: saved.reverseVertical, horizontal: saved.reverseHorizontal)
        }
        if lastWheel != found.id {
            lastWheel = found.id
            DispatchQueue.main.async { self.onWheel?(found) }
        }
        guard saved?.smooth == true, !found.isTrackpad, let lines = SmoothScroll.lines(of: event) else {
            stopSmooth()
            return false
        }
        smooth.add(x: lines.x, y: lines.y)
        startSmooth()
        return true
    }

    private func startSmooth() {
        guard smoothTimer == nil else { return }
        let now = CFAbsoluteTimeGetCurrent()
        smoothTime = now - SmoothScroll.interval
        let timer = CFRunLoopTimerCreateWithHandler(nil, now, SmoothScroll.interval, 0, 0) { [weak self] _ in self?.stepSmooth() }
        smoothTimer = timer
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .commonModes)
    }
    private func stepSmooth() {
        let now = CFAbsoluteTimeGetCurrent()
        let move = smooth.step(min(max(now - smoothTime, 0), 0.05))
        smoothTime = now
        if move != (0, 0) { SmoothScroll.event(x: move.x, y: move.y)?.post(tap: .cgSessionEventTap) }
        if !smooth.isMoving { stopSmooth() }
    }
    private func stopSmooth() {
        smooth.reset()
        if let smoothTimer { CFRunLoopTimerInvalidate(smoothTimer) }
        smoothTimer = nil
    }
}
