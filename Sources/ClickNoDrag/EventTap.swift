import Cocoa

/// 마우스 버튼 이벤트만 가로채 ClickFilter를 적용한다. 전용 스레드에서 돌아 메뉴·UI가 클릭을 늦추지 않는다.
final class EventTap {
    private let lock = NSLock()
    private var _thresholds: [Int] = []
    /// 버튼별 기준(Settings.slot 순서). 비어 있으면 보정 꺼짐
    var thresholds: [Int] {
        get { lock.withLock { _thresholds } }
        set { lock.withLock { _thresholds = newValue } }
    }
    var onResult: ((Int64, ClickFilter.Outcome) -> Void)?   // 메인 스레드에서 호출

    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var runLoop: CFRunLoop?
    private var filter = ClickFilter()                // 탭 스레드에서만 사용

    var isActive: Bool { port.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func start() -> Bool {
        if let port {
            if !CGEvent.tapIsEnabled(tap: port) { CGEvent.tapEnable(tap: port, enable: true) }
            return isActive
        }
        let types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged,
                                    .rightMouseDown, .rightMouseUp, .rightMouseDragged,
                                    .otherMouseDown, .otherMouseUp, .otherMouseDragged]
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

    private func threshold(for button: Int64) -> Double {
        let list = thresholds
        return list.isEmpty ? 0 : Double(list[Settings.slot(button)])
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        let button = event.getIntegerValueField(.mouseEventButtonNumber)
        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            filter.reset()
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            filter.down(button: button, at: event.location, time: now, threshold: threshold(for: button))
        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if filter.shouldDropDrag(button: button, at: event.location) { return nil }
        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            guard let outcome = filter.up(button: button, at: event.location, time: now) else { break }
            if outcome.kind == .corrected { event.location = outcome.start }
            DispatchQueue.main.async { self.onResult?(button, outcome) }
        default: break
        }
        return pass
    }
}
