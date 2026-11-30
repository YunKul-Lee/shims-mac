import Foundation

/// 감시 폴더에 들어온 NFD 이름을 NFC로 바꾼다.
///
/// 흐름: FSEvents 이벤트 또는 첫 훑기 → 거르기 → `SettleTracker`에서 쓰기가 끝나길 기다림
/// → 이름 변환(하위 항목은 건드리지 않음) → 폴더였다면 하위 항목을 다시 대기열에 넣음.
/// 하위 항목도 각자 쓰기가 끝나길 기다리므로, 복사 중인 폴더 안의 파일을 건드리지 않는다.
///
/// 자기가 바꾼 이름도 이벤트로 돌아오지만, 이미 NFC라 거르기에서 빠지거나 그대로 끝난다.
@MainActor
final class NFCFolderWatch {
    /// 다운로드 중인 임시 파일. 이름을 바꾸면 브라우저가 다운로드를 끝내지 못한다.
    nonisolated static let partialExtensions: Set<String> = ["download", "crdownload", "part", "partial"]

    private(set) var folders: [String] = []
    private let onResults: @MainActor ([NFCRenameResult]) -> Void
    private let tickInterval: TimeInterval
    private var tracker: SettleTracker
    private var timer: Timer?
    private var isProcessing = false
    private lazy var watcher = FolderWatcher { [weak self] in self?.handle($0) }
    /// 바꿔도 파일 시스템이 NFD로 되돌린 경로 (HFS+ 등). 다시 처리하면 끝없이 반복된다.
    private var forcedNFD: Set<String> = []

    init(
        quietPeriod: TimeInterval = 2,
        tickInterval: TimeInterval = 1,
        onResults: @escaping @MainActor ([NFCRenameResult]) -> Void
    ) {
        self.tracker = SettleTracker(quietPeriod: quietPeriod)
        self.tickInterval = tickInterval
        self.onResults = onResults
    }

    /// 감시 폴더를 바꾼다. 새로 추가된 폴더는 이미 있는 항목도 훑는다.
    func setFolders(_ newFolders: [String]) {
        let added = newFolders.filter { !folders.contains($0) }
        folders = newFolders
        watcher.watch(newFolders)
        for folder in added {
            enqueueChildren(of: folder)
        }
    }

    func stop() {
        setFolders([])
        tracker = SettleTracker(quietPeriod: tracker.quietPeriod)
        timer?.invalidate()
        timer = nil
    }

    // MARK: - 거르기

    /// 이름만 보고 처리 대상에서 뺄지 정한다.
    nonisolated static func isExcluded(name: String) -> Bool {
        name.hasPrefix(".")
            || partialExtensions.contains((name as NSString).pathExtension.lowercased())
    }

    private func handle(_ events: [FolderWatcher.Event]) {
        for event in events where event.mayHaveAppeared {
            consider(event.path)
        }
    }

    /// 이름이 NFD이거나 폴더(하위에 NFD가 있을 수 있음)면 대기열에 넣는다.
    private func consider(_ path: String) {
        let name = (path as NSString).lastPathComponent
        guard !Self.isExcluded(name: name),
              !folders.contains(path), // 감시 폴더 자체의 이름은 바꾸지 않는다
              !forcedNFD.contains(path)
        else { return }
        if !UnicodeNormalization.isNFC(name) || Self.isPlainDirectory(path) {
            tracker.note(path, now: Date())
            startTimerIfNeeded()
        }
    }

    private func enqueueChildren(of directory: String) {
        guard let children = try? FileManager.default.contentsOfDirectory(atPath: directory) else {
            return
        }
        for child in children {
            consider(directory + "/" + child)
        }
    }

    // MARK: - 처리

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // 메뉴바 창이 열려 있어도 돌도록 common 모드에 넣는다.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        // 이전 묶음을 처리하는 동안에는 대기열을 그대로 둔다.
        guard !isProcessing else { return }
        let settled = tracker.takeSettled(now: Date(), stat: Self.snapshot)
        if tracker.isEmpty {
            timer?.invalidate()
            timer = nil
        }
        guard !settled.isEmpty else { return }

        isProcessing = true
        Task {
            // 이름 하나 바꿀 때마다 부모 폴더 목록을 읽으므로 메인 스레드 밖에서 한다.
            let processed = await Task.detached(priority: .utility) {
                Self.rename(settled)
            }.value
            isProcessing = false
            finish(processed)
        }
    }

    private struct Processed: Sendable {
        var results: [NFCRenameResult] = []
        /// 이름 변환 뒤의 폴더 경로. 다음 차례로 하위를 훑는다.
        var directories: [String] = []
    }

    private nonisolated static func rename(_ paths: [String]) -> Processed {
        let renamer = NFCRenamer(recursive: false)
        var processed = Processed()
        for path in paths {
            let results = renamer.process([URL(fileURLWithPath: path)])
            processed.results += results
            let finalPath = results.last?.path ?? path
            if isPlainDirectory(finalPath) {
                processed.directories.append(finalPath)
            }
        }
        return processed
    }

    private func finish(_ processed: Processed) {
        // 감시를 멈춘 사이 끝난 묶음은 버린다.
        guard !folders.isEmpty else { return }
        for item in processed.results where item.outcome == .forcedNFDByFileSystem {
            forcedNFD.insert(item.path)
        }
        for directory in processed.directories {
            enqueueChildren(of: directory)
        }
        let changes = processed.results.filter { $0.outcome != .alreadyNFC }
        if !changes.isEmpty {
            onResults(changes)
        }
    }

    // MARK: - 파일 정보

    private nonisolated static func snapshot(_ path: String) -> SettleTracker.Snapshot? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        return SettleTracker.Snapshot(
            size: (attrs[.size] as? NSNumber)?.int64Value ?? 0,
            modified: attrs[.modificationDate] as? Date ?? .distantPast
        )
    }

    /// 심볼릭 링크와 패키지(.app 등)를 빼고 폴더인지.
    /// 패키지 안의 이름을 바꾸면 앱 서명이 깨지므로 들어가지 않는다.
    private nonisolated static func isPlainDirectory(_ path: String) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              attrs[.type] as? FileAttributeType == .typeDirectory
        else { return false }
        let isPackage = (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isPackageKey]))?
            .isPackage ?? false
        return !isPackage
    }
}
