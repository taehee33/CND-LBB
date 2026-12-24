import CoreGraphics

/// 버튼을 누른 채 기준 미만으로 움직인 드래그를 걸러 클릭으로 만든다. (이벤트 탭과 분리해 테스트 가능)
struct ClickFilter {
    enum Kind: String, CaseIterable {
        case click, corrected, missed, drag   // missed: 기준은 넘었지만 클릭이었을 수 있는 짧은 이동
    }
    struct Outcome: Equatable {
        let kind: Kind
        let start: CGPoint        // corrected면 이 위치에서 뗀 것으로 되돌린다
        let distance: Double      // px
        let duration: Double      // 초
    }

    private struct Press {
        let start: CGPoint
        let time: Double
        let threshold: Double     // 누르는 동안 설정이 바뀌어도 흔들리지 않게 고정
        var maxDistance = 0.0
        var suppressed = false
    }
    private var presses: [Int64: Press] = [:]

    mutating func reset() { presses.removeAll() }

    /// threshold 0 = 보정 꺼짐
    mutating func down(button: Int64, at p: CGPoint, time: Double, threshold: Double) {
        presses[button] = threshold > 0 ? Press(start: p, time: time, threshold: threshold) : nil
    }

    /// true면 이 드래그 이벤트를 버린다. 한 번 기준을 넘으면 그 뒤로는 모두 통과한다.
    mutating func shouldDropDrag(button: Int64, at p: CGPoint) -> Bool {
        guard var press = presses[button] else { return false }
        press.maxDistance = max(press.maxDistance, hypot(p.x - press.start.x, p.y - press.start.y))
        let drop = press.maxDistance < press.threshold
        if drop { press.suppressed = true }
        presses[button] = press
        return drop
    }

    /// 보정이 꺼져 있었거나 누름을 못 본 경우 nil
    mutating func up(button: Int64, at p: CGPoint, time: Double) -> Outcome? {
        guard let press = presses.removeValue(forKey: button) else { return nil }
        let d = max(press.maxDistance, hypot(p.x - press.start.x, p.y - press.start.y))
        let duration = time - press.time
        let kind: Kind
        if d < press.threshold { kind = press.suppressed || d > 0 ? .corrected : .click }
        else { kind = d < 10 && duration < 0.25 ? .missed : .drag }
        return Outcome(kind: kind, start: press.start, distance: d, duration: duration)
    }
}
