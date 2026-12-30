import CoreGraphics
import Foundation

/// 휠 한 칸을 작은 픽셀 이동 여러 번으로 나눈다. 남은 거리의 일정 비율씩 움직여 처음엔 빠르고 끝에서 느려진다.
struct SmoothScroll {
    static let pixelsPerLine = 40.0     // 한 줄에 움직일 거리
    static let timeConstant = 0.07      // 초. 약 0.2초면 거리의 95%를 움직인다
    static let interval = 1.0 / 120
    static let mark: Int64 = 0x434E444C // 직접 만든 이벤트 표시. 다시 받아도 처리하지 않는다

    private var remaining = (x: 0.0, y: 0.0)
    private var carry = (x: 0.0, y: 0.0)       // 아직 보내지 않은 1px 미만

    var isMoving: Bool { remaining != (0, 0) }

    mutating func reset() { remaining = (0, 0); carry = (0, 0) }

    /// 줄 단위 휠 값을 더한다. 반대로 굴리면 남은 이동을 버리고 바로 방향을 바꾼다.
    mutating func add(x: Double, y: Double) {
        Self.add(x, &remaining.x, &carry.x)
        Self.add(y, &remaining.y, &carry.y)
    }
    private static func add(_ lines: Double, _ remaining: inout Double, _ carry: inout Double) {
        guard lines != 0 else { return }
        if remaining * lines < 0 { remaining = 0; carry = 0 }
        // 천천히 굴리면 macOS가 한 칸을 한 줄보다 훨씬 작게 줄이므로 적어도 한 줄은 움직인다
        remaining += (lines < 0 ? -1 : 1) * max(abs(lines), 1) * pixelsPerLine
    }

    /// 지난 시간만큼 움직일 픽셀
    mutating func step(_ dt: Double) -> (x: Int32, y: Int32) {
        let part = 1 - exp(-dt / Self.timeConstant)
        return (Self.step(part, &remaining.x, &carry.x), Self.step(part, &remaining.y, &carry.y))
    }
    private static func step(_ part: Double, _ remaining: inout Double, _ carry: inout Double) -> Int32 {
        guard remaining != 0 else { return 0 }
        let last = abs(remaining) < 0.5
        let move = last ? remaining : remaining * part
        remaining = last ? 0 : remaining - move
        carry += move
        let whole = last ? carry.rounded() : carry.rounded(.towardZero)
        carry = last ? 0 : carry - whole
        return Int32(whole)
    }

    /// 나눠서 움직일 휠 값(줄). 트랙패드처럼 이미 부드러운 이벤트와 보조 키를 누른 스크롤(확대, 가로 스크롤 등)은 nil
    static func lines(of event: CGEvent) -> (x: Double, y: Double)? {
        guard event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0,
              event.flags.isDisjoint(with: [.maskShift, .maskControl, .maskAlternate, .maskCommand]) else { return nil }
        func value(_ fixed: CGEventField, _ line: CGEventField) -> Double {
            let f = event.getDoubleValueField(fixed)
            return f != 0 ? f : Double(event.getIntegerValueField(line))
        }
        let x = value(.scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventDeltaAxis2)
        let y = value(.scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventDeltaAxis1)
        return x == 0 && y == 0 ? nil : (x, y)
    }

    static func event(x: Int32, y: Int32) -> CGEvent? {
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0)
        e?.flags = []      // 움직이는 중에 누른 보조 키로 확대되지 않게 한다
        e?.setIntegerValueField(.eventSourceUserData, value: mark)
        return e
    }
}
