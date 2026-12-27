import Foundation

/// 창과 메뉴에 보여 줄 현재 상태
final class Status: ObservableObject {
    @Published var active = false       // 손쉬운 사용 권한이 있고 이벤트 탭이 동작 중
    @Published var corrected = 0        // 오늘 보정한 클릭
    @Published var missed = 0           // 오늘 기준을 넘은 짧은 이동
    @Published var lastWheel: String?   // 마지막으로 스크롤한 기기(Mouse.id)
}

final class Settings: ObservableObject {
    static let retentionChoices = [7, 30, 90, 180, 365, 0]   // 0 = 계속 보관
    static let thresholdChoices = [0, 2, 3, 4, 6, 8, 10]     // 0 = 보정 안 함
    static let buttonNames = ["왼쪽", "오른쪽", "휠 클릭", "뒤로", "앞으로", "그 밖의 버튼"]
    static let defaultThresholds = [3, 3, 0, 0, 0, 3]         // buttonNames 순서
    /// 이벤트 버튼 번호 → thresholds 위치. 5번부터는 '그 밖의 버튼'
    static func slot(_ button: Int64) -> Int { min(max(Int(button), 0), buttonNames.count - 1) }

    private let defaults: UserDefaults
    var onChange: (() -> Void)?

    @Published var enabled: Bool { didSet { save(enabled, "enabled") } }
    @Published var thresholds: [Int] { didSet { save(thresholds, "thresholds") } }
    /// 스크롤해서 등록한 마우스와 트랙패드
    @Published var mice: [Mouse] { didSet { save(try? JSONEncoder().encode(mice), "mice") } }
    @Published var logging: Bool { didSet { save(logging, "logging") } }
    @Published var retentionDays: Int { didSet { save(retentionDays, "retentionDays") } }
    @Published var showInDock: Bool { didSet { save(showInDock, "showInDock") } }

    @Published var autoCheckUpdates: Bool { didSet { save(autoCheckUpdates, "autoCheckUpdates") } }
    @Published var launchAtLogin: Bool { didSet { save(launchAtLogin, "launchAtLogin") } }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        defaults.register(defaults: ["enabled": true, "logging": true, "retentionDays": 30, "showInDock": false, "launchAtLogin": true, "autoCheckUpdates": true])
        enabled = defaults.bool(forKey: "enabled")
        let saved = defaults.array(forKey: "thresholds") as? [Int]
        thresholds = saved?.count == Self.buttonNames.count ? saved! : Self.defaultThresholds
        mice = defaults.data(forKey: "mice").flatMap { try? JSONDecoder().decode([Mouse].self, from: $0) } ?? []
        logging = defaults.bool(forKey: "logging")
        retentionDays = defaults.integer(forKey: "retentionDays")
        showInDock = defaults.bool(forKey: "showInDock")
        autoCheckUpdates = defaults.bool(forKey: "autoCheckUpdates")
        launchAtLogin = defaults.bool(forKey: "launchAtLogin")
    }
    private func save(_ value: Any?, _ key: String) { defaults.set(value, forKey: key); onChange?() }

    /// 처음 스크롤한 기기만 추가한다. 방향은 시스템 설정대로 시작한다.
    func register(_ mouse: Mouse) {
        if !mice.contains(where: { $0.id == mouse.id }) { mice.append(mouse) }
    }
    func rename(_ id: String, to name: String) {
        guard let i = mice.firstIndex(where: { $0.id == id }) else { return }
        mice[i].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func thresholdName(_ px: Int, slot: Int) -> String {
        (px == 0 ? "보정 안 함 · 로그 안 남김" : "\(px)px 미만") + (px == defaultThresholds[slot] ? " (기본)" : "")
    }
    /// 로그 창에 보여 줄, 지금 기록되지 않는 대상. 모두 기록 중이면 nil
    var notLoggedNote: String? {
        if !logging { return "로그 기록이 꺼져 있어 새 클릭이 남지 않습니다." }
        if !enabled { return "클릭 보정이 꺼져 있어 새 클릭이 로그에 남지 않습니다." }
        let off = zip(Self.buttonNames, thresholds).filter { $0.1 == 0 }.map(\.0)
        var notes = off.isEmpty ? [] : ["로그에 남지 않는 버튼: \(off.joined(separator: ", ")) (보정 안 함으로 설정됨)"]
        if mice.contains(where: { $0.thresholds != nil }) { notes.append("기준을 따로 정한 마우스는 그 마우스의 기준을 따릅니다.") }
        return notes.isEmpty ? nil : notes.joined(separator: " ")
    }
    static func retentionName(_ days: Int) -> String {
        switch days { case 0: "계속 보관"; case 365: "1년"; default: "\(days)일" }
    }
}
