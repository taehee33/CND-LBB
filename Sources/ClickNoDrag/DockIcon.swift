import Cocoa

/// Dock 아이콘 보이기/숨기기.
/// 아이콘을 숨기면 시스템이 잠시 뒤 앱을 비활성으로 바꿔 열려 있던 창이 다른 앱 뒤로 밀린다.
/// 전환하는 1초 동안 창을 다른 앱 창보다 위(floating)에 고정하고, 비활성이 되면 다시 활성화한다. (MissionGroup과 같은 방식)
enum DockIcon {
    private static var generation = 0
    private static var observer: NSObjectProtocol?

    static func apply(_ policy: NSApplication.ActivationPolicy, windows: [NSWindow]) {
        guard NSApp.activationPolicy() != policy else { return }
        // 쓰던 창이 맨 앞에 남도록 마지막에 올린다
        let front = windows.filter(\.isVisible).sorted { !$0.isKeyWindow && $1.isKeyWindow }
        guard policy == .accessory, !front.isEmpty else {
            NSApp.setActivationPolicy(policy)
            return
        }
        generation += 1
        let current = generation   // 1초 안에 다시 바꾸면 앞선 전환의 뒷정리는 건너뛴다
        front.forEach { $0.level = .floating }
        NSApp.setActivationPolicy(policy)

        var scheduled = false
        let reactivate = {
            scheduled = false
            guard current == generation, !NSApp.isActive else { return }
            let open = front.filter(\.isVisible)   // 그사이 닫은 창은 다시 열지 않는다
            guard !open.isEmpty else { return }
            NSApp.activate(ignoringOtherApps: true)
            open.forEach { $0.makeKeyAndOrderFront(nil) }
        }
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { _ in
            // 전환 중에는 비활성 알림이 연달아 온다. 매번 활성화하면 제목 막대가 깜빡이므로 한 번으로 묶는다
            guard !scheduled else { return }
            scheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: reactivate)
        }
        // 비활성 알림이 오지 않는 경우 대비
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: reactivate)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard current == generation else { return }
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            front.forEach { $0.level = .normal }
        }
    }
}
