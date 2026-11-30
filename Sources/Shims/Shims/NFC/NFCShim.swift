import SwiftUI

/// 한글 파일명 NFD → NFC 변환 shim.
/// 입력 경로: 메뉴바 창에 드래그 앤 드롭, Finder 우클릭 메뉴(ShimsFinderSync 확장).
@MainActor
@Observable
final class NFCShim: Shim {
    let id = "nfc"
    let name = "한글 파일명 변환"
    let systemImage = "character.textbox"
    let summary = "macOS가 NFD로 저장한 한글 파일명을 윈도우에서도 깨지지 않는 NFC로 바꿉니다."

    enum SettingsKey {
        static let recursive = "nfc.recursive"
        /// shim을 끄면서 Shims가 Finder 확장을 껐는지. 사용자가 직접 끈 것과 구분해,
        /// 다시 켤 때 Shims가 끈 경우에만 확장을 되살린다.
        static let finderExtensionDisabledByShim = "nfc.finderExtensionDisabledByShim"
        static let watchedFolders = "nfc.watchedFolders"
    }

    enum Action {
        static let convert = "convert"
    }

    /// 드롭과 Finder 요청이 겹칠 수 있으므로 진행 중인 작업 수를 센다.
    private var runningBatches = 0
    var isProcessing: Bool { runningBatches > 0 }
    private(set) var lastSummary: NFCBatchSummary?

    private(set) var watchedFolders: [String] =
        UserDefaults.standard.stringArray(forKey: SettingsKey.watchedFolders) ?? []
    /// 감시 폴더에서 바뀐 항목. 최근 것이 앞에 온다.
    private(set) var recentWatchResults: [NFCRenameResult] = []
    /// 앱이 시작된 뒤 감시 폴더에서 NFC로 바꾼 항목 수. `recentWatchResults`는 잘리므로 따로 센다.
    private(set) var watchRenamedCount = 0
    @ObservationIgnored private var folderWatch: NFCFolderWatch!
    @ObservationIgnored private var isActive = false

    init() {
        folderWatch = NFCFolderWatch { [weak self] in self?.recordWatchResults($0) }
    }

    func makeMenuView() -> AnyView {
        AnyView(NFCDropView(shim: self))
    }

    func makeSettingsView() -> AnyView {
        AnyView(NFCSettingsView(shim: self))
    }

    func activate() {
        isActive = true
        folderWatch.setFolders(watchedFolders)
        restoreFinderExtension()
    }

    func deactivate() {
        isActive = false
        folderWatch.stop()
        disableFinderExtension()
    }

    // Finder 우클릭 메뉴는 지금 이 shim만 쓴다. 다른 shim이 메뉴를 추가하면
    // "메뉴를 쓰는 shim이 하나라도 켜져 있으면 확장을 켠다"로 옮겨야 한다.
    private func restoreFinderExtension() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: SettingsKey.finderExtensionDisabledByShim) else { return }
        defaults.removeObject(forKey: SettingsKey.finderExtensionDisabledByShim)
        FinderExtension.setEnabled(true)
    }

    private func disableFinderExtension() {
        guard FinderExtension.isEnabled else { return }
        UserDefaults.standard.set(true, forKey: SettingsKey.finderExtensionDisabledByShim)
        FinderExtension.setEnabled(false)
    }

    // MARK: - 감시 폴더

    func addWatchedFolder(_ path: String) {
        guard !watchedFolders.contains(path) else { return }
        setWatchedFolders(watchedFolders + [path])
    }

    func removeWatchedFolder(_ path: String) {
        setWatchedFolders(watchedFolders.filter { $0 != path })
    }

    private func setWatchedFolders(_ folders: [String]) {
        watchedFolders = folders
        UserDefaults.standard.set(folders, forKey: SettingsKey.watchedFolders)
        if isActive {
            folderWatch.setFolders(folders)
        }
    }

    private func recordWatchResults(_ results: [NFCRenameResult]) {
        recentWatchResults = Array((results.reversed() + recentWatchResults).prefix(20))
        let summary = NFCBatchSummary(results: results)
        watchRenamedCount += summary.renamed
        // 조용히 처리하되, 사용자가 손봐야 하는 경우만 알린다.
        if !summary.conflicts.isEmpty || !summary.failures.isEmpty || !summary.forcedNFD.isEmpty {
            Notifier.post(title: "\(name) · 감시 폴더", body: summary.notificationText)
        }
    }

    /// iCloud Drive, Dropbox·OneDrive·Google Drive(File Provider) 등 동기화되는 폴더인지.
    static func isCloudSynced(_ path: String) -> Bool {
        if path.contains("/Library/Mobile Documents/") || path.contains("/Library/CloudStorage/") {
            return true
        }
        let values = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isUbiquitousItemKey])
        return values?.isUbiquitousItem ?? false
    }

    func handle(_ request: ShimURL.Request) -> Bool {
        guard request.action == Action.convert, !request.paths.isEmpty else { return false }
        // Finder에서는 NFC/NFD 이름이 똑같아 보이므로 결과를 알림으로 알려준다.
        convert(request.paths.map { URL(fileURLWithPath: $0) }, notify: true)
        return true
    }

    func convert(_ urls: [URL], notify: Bool = false) {
        guard !urls.isEmpty else { return }
        let renamer = NFCRenamer(
            recursive: UserDefaults.standard.object(forKey: SettingsKey.recursive) as? Bool ?? true
        )
        runningBatches += 1
        Task {
            let results = await Task.detached(priority: .userInitiated) {
                renamer.process(urls)
            }.value
            let summary = NFCBatchSummary(results: results)
            lastSummary = summary
            runningBatches -= 1
            if notify {
                Notifier.post(title: name, body: summary.notificationText)
            }
        }
    }
}

struct NFCBatchSummary: Sendable {
    let renamed: Int
    let alreadyNFC: Int
    let forcedNFD: [String]
    let conflicts: [String]
    let failures: [(path: String, message: String)]

    init(results: [NFCRenameResult]) {
        var renamed = 0, alreadyNFC = 0
        var forcedNFD: [String] = [], conflicts: [String] = []
        var failures: [(String, String)] = []
        for result in results {
            switch result.outcome {
            case .renamed: renamed += 1
            case .alreadyNFC: alreadyNFC += 1
            case .forcedNFDByFileSystem: forcedNFD.append(result.path)
            case .conflict: conflicts.append(result.path)
            case .failed(let message): failures.append((result.path, message))
            }
        }
        self.renamed = renamed
        self.alreadyNFC = alreadyNFC
        self.forcedNFD = forcedNFD
        self.conflicts = conflicts
        self.failures = failures
    }

    var notificationText: String {
        var parts = ["\(renamed)개 변환", "\(alreadyNFC)개는 이미 NFC"]
        if !forcedNFD.isEmpty { parts.append("\(forcedNFD.count)개는 볼륨이 NFD로 되돌림") }
        if !conflicts.isEmpty { parts.append("\(conflicts.count)개 이름 충돌로 건너뜀") }
        if !failures.isEmpty { parts.append("\(failures.count)개 실패") }
        return parts.joined(separator: " · ")
    }
}
