import CoreGraphics
import Foundation
import IOKit

/// 휠을 굴려 등록한 마우스와 그 마우스의 휠 방향
struct Mouse: Codable, Identifiable, Equatable {
    let id: String              // "제조사:제품" (예: 046d:c54d). 다시 연결해도 같다
    let product: String         // macOS가 알려 주는 이름
    var name = ""               // 직접 붙인 이름. 비어 있으면 product를 쓴다
    var reverseVertical = false
    var reverseHorizontal = false

    var displayName: String { name.isEmpty ? product : name }
}

/// 스크롤 이벤트를 보낸 기기를 찾는다.
/// 공개 API로는 알 수 없어 비공개 함수 두 개를 실행 중에 찾아 쓰고, 없으면 휠 기능만 꺼진다.
enum WheelSource {
    private typealias CopyHIDEvent = @convention(c) (CGEvent) -> Unmanaged<AnyObject>?
    private typealias GetSenderID = @convention(c) (AnyObject) -> UInt64
    private typealias GetFloat = @convention(c) (AnyObject, Int32) -> Double
    private typealias SetFloat = @convention(c) (AnyObject, Int32, Double) -> Void

    private static func find<T>(_ name: String, as type: T.Type) -> T? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) }
    }
    private static let copyHIDEvent = find("CGEventCopyIOHIDEvent", as: CopyHIDEvent.self)
    private static let getSenderID = find("IOHIDEventGetSenderID", as: GetSenderID.self)
    private static let getFloat = find("IOHIDEventGetFloatValue", as: GetFloat.self)
    private static let setFloat = find("IOHIDEventSetFloatValue", as: SetFloat.self)

    static var isAvailable: Bool { copyHIDEvent != nil && getSenderID != nil }

    static func senderID(of event: CGEvent) -> UInt64? {
        guard let hid = copyHIDEvent?(event)?.takeRetainedValue(), let id = getSenderID?(hid), id != 0 else { return nil }
        return id
    }

    /// 트랙패드이거나 어떤 기기인지 알 수 없으면 nil
    static func mouse(senderID: UInt64) -> Mouse? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(senderID))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func property(_ key: String) -> Any? {
            IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, kCFAllocatorDefault,
                                            IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents))
        }
        return mouse(vendor: property("VendorID") as? Int, product: property("ProductID") as? Int,
                     name: property("Product") as? String, acceleration: property("HIDPointerAccelerationType") as? String)
    }

    static func mouse(vendor: Int?, product: Int?, name: String?, acceleration: String?) -> Mouse? {
        guard let vendor, let product, vendor != 0 else { return nil }   // 0은 맥에 내장된 기기
        let name = name ?? "마우스"
        if acceleration == "HIDTrackpadAcceleration" || name.localizedCaseInsensitiveContains("trackpad") { return nil }
        return Mouse(id: String(format: "%04x:%04x", vendor, product), product: name)
    }

    // MARK: 방향 뒤집기 (LinearMouse의 ScrollWheelEventView 방식을 참고. Resources/ThirdPartyNotices.txt)

    /// 포인터 속도와 가속은 건드리지 않고, 이 이벤트의 스크롤 값 부호만 바꾼다.
    static func reverse(_ event: CGEvent, vertical: Bool, horizontal: Bool) {
        if vertical { negate(event, .scrollWheelEventDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventPointDeltaAxis1) }
        if horizontal { negate(event, .scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventPointDeltaAxis2) }
        // 원본 HID 값을 직접 읽는 앱도 같은 방향으로 움직이게 한다
        guard let hid = copyHIDEvent?(event)?.takeRetainedValue(), let getFloat, let setFloat else { return }
        let scrollX: Int32 = 6 << 16, scrollY = scrollX + 1      // kIOHIDEventFieldScrollX, Y
        if vertical { setFloat(hid, scrollY, -getFloat(hid, scrollY)) }
        if horizontal { setFloat(hid, scrollX, -getFloat(hid, scrollX)) }
    }

    /// 줄 값을 쓰면 나머지 값이 다시 계산되므로 모두 읽은 뒤 줄 값부터 쓴다.
    private static func negate(_ e: CGEvent, _ line: CGEventField, _ fixed: CGEventField, _ point: CGEventField) {
        let l = e.getIntegerValueField(line), f = e.getDoubleValueField(fixed), p = e.getIntegerValueField(point)
        e.setIntegerValueField(line, value: -l)
        e.setDoubleValueField(fixed, value: -f)
        e.setIntegerValueField(point, value: -p)
    }
}
