import Foundation

struct LogEntry: Identifiable, Equatable {
    let id: Int
    let time: String
    let button: Int64
    let kind: ClickFilter.Kind
    let distance: Double
    let milliseconds: Int

    var line: String { "\(time),\(button),\(kind.rawValue),\(String(format: "%.1f", distance)),\(milliseconds)\n" }

    init(id: Int, time: String, button: Int64, kind: ClickFilter.Kind, distance: Double, milliseconds: Int) {
        self.id = id; self.time = time; self.button = button; self.kind = kind
        self.distance = distance; self.milliseconds = milliseconds
    }
    init?(id: Int, line: Substring) {
        let f = line.split(separator: ",")
        guard f.count == 5, let b = Int64(f[1]), let k = ClickFilter.Kind(rawValue: String(f[2])),
              let d = Double(f[3]), let ms = Int(f[4]) else { return nil }
        self.init(id: id, time: String(f[0]), button: b, kind: k, distance: d, milliseconds: ms)
    }
}

/// 하루에 파일 하나(yyyy-MM-dd.csv). 클릭 위치와 사용 중인 앱은 기록하지 않는다. 메인 스레드에서만 사용.
final class LogStore {
    static let assumedBytesPerDay = 32_000   // 기록이 하루치도 없을 때: 하루 약 1,000번 클릭 가정

    let directory: URL
    private var handle: FileHandle?
    private var handleDay = ""

    init(directory: URL) { self.directory = directory }

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = format
        return f
    }
    private static let dayFormat = formatter("yyyy-MM-dd")
    private static let timeFormat = formatter("HH:mm:ss.SSS")
    static func day(_ date: Date) -> String { dayFormat.string(from: date) }

    private func url(_ day: String) -> URL { directory.appendingPathComponent(day + ".csv") }

    func append(button: Int64, outcome: ClickFilter.Outcome, date: Date = Date()) {
        let day = Self.day(date)
        do {
            if handle == nil || handleDay != day {
                try? handle?.close()
                handle = nil
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                if !FileManager.default.fileExists(atPath: url(day).path) { try Data().write(to: url(day)) }
                handle = try FileHandle(forWritingTo: url(day))
                try handle?.seekToEnd()
                handleDay = day
            }
            let e = LogEntry(id: 0, time: Self.timeFormat.string(from: date), button: button, kind: outcome.kind,
                             distance: outcome.distance, milliseconds: Int(outcome.duration * 1000))
            try handle?.write(contentsOf: Data(e.line.utf8))
        } catch {
            handle = nil
            NSLog("\(AppInfo.name) log: \(error)")
        }
    }

    /// 최신 날짜부터. 날짜 이름이 아닌 파일은 건드리지 않도록 제외한다.
    func days() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.filter { $0.hasSuffix(".csv") }.map { String($0.dropLast(4)) }
            .filter { Self.dayFormat.date(from: $0).map(Self.day) == $0 }.sorted(by: >)
    }

    /// 최신 기록부터
    func entries(day: String) -> [LogEntry] {
        guard let text = try? String(contentsOf: url(day), encoding: .utf8) else { return [] }
        return text.split(separator: "\n").enumerated().compactMap { LogEntry(id: $0, line: $1) }.reversed()
    }

    func size(day: String) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: url(day).path))?[.size] as? Int) ?? 0
    }
    var totalSize: Int { days().reduce(0) { $0 + size(day: $1) } }

    /// 오늘을 뺀 최근 30개 기록일의 평균. 없으면 nil
    func measuredBytesPerDay(now: Date = Date()) -> Int? {
        let past = days().filter { $0 < Self.day(now) }.prefix(30)
        return past.isEmpty ? nil : past.reduce(0) { $0 + size(day: $1) } / past.count
    }

    /// 오늘을 포함해 최근 keep일을 남길 때 지워질 날짜. keep 0 = 계속 보관
    func expired(keep: Int, now: Date = Date()) -> [String] {
        guard keep > 0, let first = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1 - keep, to: now) else { return [] }
        return days().filter { $0 < Self.day(first) }
    }
    func prune(keep: Int, now: Date = Date()) { remove(expired(keep: keep, now: now)) }
    func removeAll() { remove(days()) }

    private func remove(_ list: [String]) {
        for day in list {
            if day == handleDay { try? handle?.close(); handle = nil }
            try? FileManager.default.removeItem(at: url(day))
        }
    }
}
