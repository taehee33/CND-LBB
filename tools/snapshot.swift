// 화면 확인용: 설정·로그·업데이트 창을 예시 데이터로 그려 PNG로 저장
// swift build && B=$(swift build --show-bin-path) && swiftc -parse-as-library -I $B $B/BatteryCore.o \
//   $(ls Sources/MouseApp/*.swift | grep -v main.swift) tools/snapshot.swift -o build/snap && build/snap <폴더>
import BatteryCore
import SwiftUI
import ServiceManagement
@main struct SnapshotTool {
    @MainActor static func main() async throws {
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cnd-snap-\(getpid())")
        let log = LogStore(directory: dir)
        let kinds: [(ClickFilter.Kind, Double)] = [(.click, 0), (.corrected, 1.5), (.click, 0), (.missed, 4.7), (.drag, 312.4)]
        for i in 0..<40 {
            let k = kinds[i % 5]
            log.append(button: i % 7 == 0 ? 3 : 0, outcome: .init(kind: k.0, start: .zero, distance: k.1, duration: 0.08 + Double(i * 37 % 60) / 1000),
                       date: Date().addingTimeInterval(Double(i - 40) * 2.7))
        }
        let d = UserDefaults(suiteName: "cnd-snap")!
        NSApplication.shared.setActivationPolicy(.accessory)
        func snap(_ w: NSWindow, _ name: String) {
            w.appearance = NSAppearance(named: .aqua)
            w.center(); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            // 화면 기록 권한이 있으면 보이는 그대로, 없으면 뷰만 그려서 저장
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-x", "-o", "-l\(w.windowNumber)", out.appendingPathComponent(name).path]
            try? FileManager.default.removeItem(at: out.appendingPathComponent(name))
            try? p.run(); p.waitUntilExit()
            if FileManager.default.fileExists(atPath: out.appendingPathComponent(name).path) { return }
            let view = w.contentView!.superview!      // 제목·탭 막대까지
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
        }
        let settings = Settings(defaults: d), status = Status()
        settings.mice = [Mouse(id: "046d:c54d", product: "USB Receiver", name: "DEX2", reverseVertical: true), Mouse(id: "046d:b034", product: "MX Master 3S")]
        status.lastWheel = "046d:c54d"
        status.active = true; status.corrected = 15; status.missed = 3
        let battery = BatteryModel(defaults: d, saved: Snapshot(devices: [
            Device(id: "1133-16568", name: "PRO X SUPERLIGHT 2 DEX", kind: .mouse, percent: 82, connection: "LIGHTSPEED", hoursLeft: 60, source: .ghub, location: WheelSource.location(vendor: 0x46d, product: 0xc54d)),
            Device(id: "1133-45108", name: "MX Master 3S", kind: .mouse, percent: 41, connection: "블루투스", source: .macOS),
            Device(id: "1133-45928", name: "G715", kind: .keyboard, percent: 22, connection: "블루투스", source: .macOS),
        ], lowThreshold: 25, updatedAt: .now))
        let w = makeSettingsWindow(settings: settings, status: status, battery: battery, log: log, agent: .mainApp, openLog: {})
        for i in 0..<6 {
            (w.contentViewController as! NSTabViewController).selectedTabViewItemIndex = i
            snap(w, "tab\(i).png")
        }
        snap(NSWindow(contentViewController: NSHostingController(rootView: VStack(alignment: .leading) {
            BarRoot(battery: battery, settings: settings, status: status); MenuBatteries(battery: battery)
        })), "menu.png")
        let l = NSWindow(contentViewController: NSHostingController(rootView: LogView(settings: settings, log: log)))
        l.title = "\(AppInfo.name) 로그"
        l.setContentSize(NSSize(width: 640, height: 420))
        snap(l, "log.png")
        // 실제 GitHub 응답 확인
        let sample = try await Updater.fetchLatest(repo: "taehee33/MissionGroup")
        print("MissionGroup 최신:", sample?.version ?? "없음")
        let a = Updater.updateAlert(sample!); a.layout()
        snap(a.window, "update.png")
        try? FileManager.default.removeItem(at: dir)
    }
}
