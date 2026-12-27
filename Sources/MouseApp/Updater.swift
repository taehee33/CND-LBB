import AppKit

/// GitHub 릴리스로 새 버전 확인 (MissionGroup과 같은 방식).
/// 새 버전이 있으면 알림 창에서 릴리스 페이지를 연다. 앱이 직접 내려받거나 설치하지는 않는다.
@MainActor
enum Updater {
    /// 새 앱의 GitHub 저장소("사용자/저장소"). 비어 있으면 업데이트 확인을 하지 않고 화면에서도 숨긴다.
    nonisolated static let repo = ""
    nonisolated static var isAvailable: Bool { !repo.isEmpty }
    nonisolated static let repoURL = URL(string: "https://github.com/\(repo)")!
    nonisolated static let releasesURL = URL(string: "https://github.com/\(repo)/releases/latest")!

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    struct Release: Decodable, Equatable {
        let tag_name: String
        let html_url: String
        let body: String?
        let draft: Bool
        let prerelease: Bool
        var version: String { tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV")) }
        /// 이 저장소의 주소일 때만 그대로 연다
        var page: URL {
            html_url.hasPrefix("https://github.com/\(Updater.repo)/") ? URL(string: html_url) ?? Updater.releasesURL : Updater.releasesURL
        }
    }

    // MARK: 자동 확인

    /// 한 시간마다, 그리고 잠자기에서 깨어날 때 하루가 지났는지 본다 (실제 요청은 하루 한 번).
    static func startAutoCheck() {
        guard isAvailable, scheduler == nil else { return }
        checkInBackgroundIfDue()
        let s = NSBackgroundActivityScheduler(identifier: AppInfo.id + ".updateCheck")
        s.repeats = true
        s.interval = 3600
        s.tolerance = 900
        s.qualityOfService = .utility
        s.schedule { done in
            DispatchQueue.main.async { MainActor.assumeIsolated { checkInBackgroundIfDue() } }
            done(.finished)
        }
        scheduler = s
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            // 깨어난 직후엔 네트워크가 아직 안 붙어 있을 수 있어 조금 기다린다
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { MainActor.assumeIsolated { checkInBackgroundIfDue() } }
        }
    }
    private static var scheduler: NSBackgroundActivityScheduler?

    static func checkInBackgroundIfDue() {
        let d = UserDefaults.standard
        guard d.bool(forKey: "autoCheckUpdates") else { return }
        if let last = d.object(forKey: "lastUpdateCheck") as? Date, Date().timeIntervalSince(last) < 24 * 3600 { return }
        Task { await check(userInitiated: false) }
    }

    /// 직접 누른 확인: 결과를 항상 알려 준다
    static func checkNow() { Task { await check(userInitiated: true) } }

    // MARK: 확인

    private static var checking = false      // 확인이 겹쳐도 알림은 하나만
    private static var userWaiting = false   // 자동 확인 도중 직접 누르면 그 결과를 알려 준다

    private static func check(userInitiated: Bool) async {
        if userInitiated { userWaiting = true }
        guard !checking else { return }
        checking = true
        defer { checking = false; userWaiting = false }
        let d = UserDefaults.standard
        do {
            let latest = try await fetchLatest()
            d.set(Date(), forKey: "lastUpdateCheck")
            guard let latest else {
                if userWaiting { await alert("아직 공개된 버전이 없습니다", "지금 쓰는 버전은 \(currentVersion)입니다.") }
                return
            }
            guard !latest.draft, !latest.prerelease, isNewer(latest.version, than: currentVersion) else {
                if userWaiting { await alert("최신 버전입니다", "\(AppInfo.name) \(currentVersion)이 가장 최신 버전입니다.") }
                return
            }
            while NSApp.modalWindow != nil { try await Task.sleep(for: .milliseconds(500)) }
            if !userWaiting, d.string(forKey: "skippedVersion") == latest.version { return }
            switch await run(updateAlert(latest)) {
            case .alertFirstButtonReturn: NSWorkspace.shared.open(latest.page)
            case .alertThirdButtonReturn: d.set(latest.version, forKey: "skippedVersion")
            default: break
            }
            d.set(Date(), forKey: "lastUpdateCheck")   // 알림을 닫은 때부터 하루를 센다
        } catch {
            if userWaiting {
                await alert("업데이트를 확인하지 못했습니다", "인터넷 연결을 확인한 뒤 다시 시도해 주세요.\n(\(error.localizedDescription))")
            }
        }
    }

    /// 공개된 릴리스(또는 저장소)가 없으면 nil
    static func fetchLatest(repo: String = Updater.repo) async throws -> Release? {
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("\(AppInfo.id)/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: req)
        return try parse(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
    }

    nonisolated static func parse(status: Int, data: Data) throws -> Release? {
        if status == 404 { return nil }
        guard status == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Release.self, from: data)
    }

    /// "0.10.0" > "0.9.1" 처럼 숫자 단위로 비교
    nonisolated static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }, pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    // MARK: 알림 창

    static func updateAlert(_ r: Release) -> NSAlert {
        let a = NSAlert()
        a.messageText = "새 버전 \(AppInfo.name) \(r.version)이 나왔습니다"
        a.informativeText = "지금 쓰는 버전은 \(currentVersion)입니다."
        if let notes = r.body, let view = releaseNotesView(notes) { a.accessoryView = view }
        a.addButton(withTitle: "다운로드 페이지 열기")
        a.addButton(withTitle: "나중에")
        a.addButton(withTitle: "이 버전 건너뛰기")
        return a
    }

    private static func alert(_ title: String, _ text: String) async {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        _ = await run(a)
    }

    /// 메인 큐 작업 안에서 모달을 띄우면 그동안 다른 메인 큐 작업(클릭 로그 기록)이 밀리므로 런 루프에서 띄운다.
    private static func run(_ a: NSAlert) async -> NSApplication.ModalResponse {
        a.window.preventsApplicationTerminationWhenModal = false   // 자리를 비운 사이 뜬 알림이 재시동을 막지 않게
        return await withCheckedContinuation { done in
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated {
                    NSApp.activate(ignoringOtherApps: true)
                    done.resume(returning: a.runModal())
                }
            }
        }
    }

    /// 릴리스 노트 마크다운에서 "새로운 점" 부분만 골라 서식 있는 글로 보여 주는 스크롤 영역
    static func releaseNotesView(_ markdown: String) -> NSView? {
        let text = formattedNotes(markdown)
        guard text.length > 0 else { return nil }
        let width: CGFloat = 360
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 10))
        tv.isEditable = false
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.textContainerInset = NSSize(width: 8, height: 8)
        tv.textContainer?.widthTracksTextView = true
        tv.textStorage?.setAttributedString(text)
        tv.layoutManager?.ensureLayout(for: tv.textContainer!)
        let used = tv.layoutManager?.usedRect(for: tv.textContainer!).height ?? 100
        let height = min(used + 16, 240)
        tv.frame.size.height = max(used + 16, height)

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        scroll.hasVerticalScroller = used + 16 > height
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.documentView = tv
        let box = NSBox(frame: scroll.frame)
        box.boxType = .custom
        box.cornerRadius = 8
        box.borderWidth = 0
        box.fillColor = NSColor.quaternaryLabelColor.withAlphaComponent(0.15)
        box.contentViewMargins = .zero
        box.contentView = scroll
        return box
    }

    private static func formattedNotes(_ markdown: String) -> NSAttributedString {
        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        // 첫 "## " 섹션(새로운 점)만. 섹션 제목이 없으면 전체에서 설치·해시·서명 줄만 뺀다.
        var picked: [String] = []
        if let start = lines.firstIndex(where: { $0.hasPrefix("## ") }) {
            for line in lines[(start + 1)...] {
                if line.hasPrefix("## ") { break }
                picked.append(line)
            }
        } else {
            picked = lines.filter { !$0.hasPrefix("SHA-256") && !$0.contains("Generated with") }
        }

        let body = NSFont.systemFont(ofSize: 12)
        let bold = NSFont.boldSystemFont(ofSize: 12)
        let mono = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        let out = NSMutableAttributedString()
        for raw in picked {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let isBullet = line.hasPrefix("- ") || line.hasPrefix("* ")
            if isBullet { line.removeFirst(2) }
            let para = NSMutableParagraphStyle()
            para.paragraphSpacing = 6
            para.lineSpacing = 2
            para.lineBreakStrategy = [.standard, .hangulWordPriority]   // 한글을 단어 중간에서 자르지 않는다
            if isBullet {
                para.headIndent = 14
                para.firstLineHeadIndent = 0
                para.tabStops = [NSTextTab(textAlignment: .left, location: 14)]
            }
            let piece = NSMutableAttributedString(string: isBullet ? "•\t" : "",
                                                  attributes: [.font: body, .foregroundColor: NSColor.secondaryLabelColor])
            piece.append(inlineMarkdown(line, body: body, bold: bold, mono: mono))
            piece.append(NSAttributedString(string: "\n"))
            piece.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: piece.length))
            out.append(piece)
        }
        if out.length > 0 { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    /// **굵게**와 `코드`만 처리. 표준 마크다운 파서는 `**확인…**으로`처럼 닫는 ** 뒤에 한글이 붙으면
    /// 굵게로 보지 않아서 직접 짝을 맞춘다.
    private static func inlineMarkdown(_ s: String, body: NSFont, bold: NSFont, mono: NSFont) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let base: [NSAttributedString.Key: Any] = [.font: body, .foregroundColor: NSColor.labelColor]
        var rest = Substring(s)
        while !rest.isEmpty {
            if rest.hasPrefix("`"), let end = rest.dropFirst().firstIndex(of: "`") {
                var attrs = base
                attrs[.font] = mono
                attrs[.backgroundColor] = NSColor.quaternaryLabelColor.withAlphaComponent(0.18)
                out.append(NSAttributedString(string: "\u{2009}" + rest[rest.index(after: rest.startIndex)..<end] + "\u{2009}", attributes: attrs))
                rest = rest[rest.index(after: end)...]
            } else if rest.hasPrefix("**"), let end = rest.dropFirst(2).range(of: "**") {
                out.append(inlineMarkdown(String(rest[rest.index(rest.startIndex, offsetBy: 2)..<end.lowerBound]), body: bold, bold: bold, mono: mono))
                rest = rest[end.upperBound...]
            } else {
                let next = rest.dropFirst().firstIndex(where: { $0 == "`" || $0 == "*" }) ?? rest.endIndex
                out.append(NSAttributedString(string: String(rest[..<next]), attributes: base))
                rest = rest[next...]
            }
        }
        return out
    }
}
