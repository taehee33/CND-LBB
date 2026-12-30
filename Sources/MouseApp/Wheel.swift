import BatteryCore
import CoreGraphics
import Foundation
import IOKit

/// 스크롤해서 등록한 마우스나 트랙패드와 그 기기의 설정
struct Mouse: Codable, Identifiable, Equatable {
    let id: String              // "제조사:제품" (예: 046d:c54d)이나 내장 트랙패드. 다시 연결해도 같다
    let product: String         // macOS가 알려 주는 이름
    var name = ""               // 직접 붙인 이름. 비어 있으면 product를 쓴다
    var reverseVertical = false
    var reverseHorizontal = false
    // 나중에 추가한 값은 이전에 저장한 목록도 읽을 수 있게 옵셔널로 둔다
    var trackpad: Bool?         // 트랙패드면 true
    var smooth: Bool?           // true면 부드러운 스크롤. 마우스에만 쓴다
    var thresholds: [Int]?      // 이 마우스만의 버튼별 클릭 보정 기준. nil이면 공통 기준

    static let builtInTrackpad = Mouse(id: "builtin-trackpad", product: "내장 트랙패드", trackpad: true)
    var isTrackpad: Bool { trackpad == true }

    /// 이 마우스에서 누른 버튼에 쓸 기준. 공통 기준이 비어 있으면 클릭 보정이 꺼진 것이다.
    static func threshold(slot: Int, common: [Int], mouse: Mouse?) -> Int {
        guard !common.isEmpty else { return 0 }
        let own = mouse?.thresholds
        return own?.count == common.count ? own![slot] : common[slot]
    }

    /// 직접 붙인 이름, 배터리에서 알아낸 제품 이름, macOS가 알려 준 이름 순서로 쓴다.
    func displayName(_ battery: Device?) -> String { name.isEmpty ? battery?.name ?? product : name }

    /// 이 마우스의 배터리. 휠을 굴리지 않아도 지금 꽂힌 위치로 찾는다.
    func battery(in snapshot: Snapshot, location: (Int, Int) -> Int? = WheelSource.location) -> Device? {
        let ids = id.split(separator: ":").compactMap { Int($0, radix: 16) }
        guard ids.count == 2 else { return nil }
        return snapshot.pointer(isTrackpad ? .trackpad : .mouse, vendor: ids[0], product: ids[1], location: location(ids[0], ids[1]))
    }
}

/// 스크롤이나 클릭을 보낸 기기를 찾는다.
/// 공개 API로는 알 수 없어 비공개 함수 두 개를 실행 중에 찾아 쓰고, 없으면 기기별 설정만 꺼진다.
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

    /// 어떤 기기인지 알 수 없으면 nil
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
        guard let vendor, let product else { return nil }
        let trackpad = acceleration == "HIDTrackpadAcceleration" || name?.localizedCaseInsensitiveContains("trackpad") == true
        if vendor == 0 { return trackpad ? .builtInTrackpad : nil }      // 0은 맥에 내장된 기기
        return Mouse(id: String(format: "%04x:%04x", vendor, product), product: name ?? (trackpad ? "트랙패드" : "마우스"),
                     trackpad: trackpad ? true : nil)
    }

    /// 연결된 기기가 꽂힌 USB 위치
    static func location(vendor: Int, product: Int) -> Int? {
        guard let match = IOServiceMatching("IOHIDDevice") as NSMutableDictionary? else { return nil }
        match["VendorID"] = vendor
        match["ProductID"] = product
        let service = IOServiceGetMatchingService(kIOMainPortDefault, match)
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return IORegistryEntryCreateCFProperty(service, "LocationID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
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
