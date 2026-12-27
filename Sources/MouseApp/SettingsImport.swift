import Foundation

/// 처음 켤 때 이전 앱에서 정해 둔 설정을 앱마다 한 번만 복사한다. 이전 앱 쪽은 읽기만 한다.
struct SettingsImport {
    let source: String
    private let doneKey: String
    /// 사용자가 고른 설정만. 오늘 횟수나 이미 보낸 알림처럼 앱이 스스로 남긴 값은 옮기지 않는다.
    private let keys: [String]

    static let clickNoDrag = SettingsImport(
        source: "com.hantaehee.clicknodrag", doneKey: "importedClickNoDrag",
        keys: ["enabled", "thresholds", "logging", "retentionDays", "showInDock", "launchAtLogin", "autoCheckUpdates"])
    static let lowbluebattery = SettingsImport(
        source: "com.lowbluebattery.app", doneKey: "importedLowbluebattery",
        keys: ["barStyle", "lowThreshold", "mediumThreshold", "showsLevels", "fullThreshold", "alertsEnabled",
               "hiddenDevices", "hoursHiddenDevices", "appearances"])

    func runOnce(into d: UserDefaults) { runOnce(into: d, from: UserDefaults.standard.persistentDomain(forName: source)) }

    func runOnce(into d: UserDefaults, from old: [String: Any]?) {
        guard !d.bool(forKey: doneKey) else { return }
        for key in keys {
            if let value = old?[key] { d.set(value, forKey: key) }
        }
        d.set(true, forKey: doneKey)
    }
}
