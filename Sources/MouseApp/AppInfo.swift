import Foundation

/// 화면에 보이는 이름은 Info.plist의 CFBundleName 한 곳에서만 정한다. 이름이 바뀌어도 앱 ID와 저장 위치는 그대로 둔다.
enum AppInfo {
    static let id = "com.hantaehee.mouse"
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "CND+LBB"
    static let supportDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(id)
}
