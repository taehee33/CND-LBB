import Foundation

/// 처음 켤 때 ClickNoDrag에서 정해 둔 설정을 한 번만 복사한다. ClickNoDrag 쪽은 읽기만 한다.
enum SettingsImport {
    static let source = "com.hantaehee.clicknodrag"
    private static let doneKey = "importedClickNoDrag"
    /// 사용자가 고른 설정만. 오늘 횟수나 실행 상태처럼 앱이 스스로 남긴 값은 옮기지 않는다.
    private static let keys = ["enabled", "thresholds", "logging", "retentionDays", "showInDock", "launchAtLogin", "autoCheckUpdates"]

    static func runOnce(into d: UserDefaults, from old: [String: Any]?) {
        guard !d.bool(forKey: doneKey) else { return }
        for key in keys {
            if let value = old?[key] { d.set(value, forKey: key) }
        }
        d.set(true, forKey: doneKey)
    }
}
