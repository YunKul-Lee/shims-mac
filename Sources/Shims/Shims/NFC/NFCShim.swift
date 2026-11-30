import SwiftUI

/// 한글 파일명 NFD → NFC 변환 shim.
/// 입력 경로: 메뉴바 창에 드래그 앤 드롭, Finder 우클릭 메뉴(ShimsFinderSync 확장).
@MainActor
@Observable
final class NFCShim: Shim {
    let id = "nfc"
    let name = "NFC 파일명"
    let systemImage = "character.textbox"
    let summary = "macOS가 NFD로 저장한 한글 파일명을 윈도우에서도 깨지지 않는 NFC로 바꿉니다."

    enum SettingsKey {
        static let recursive = "nfc.recursive"
        /// shim을 끄면서 Shims가 Finder 확장을 껐는지. 사용자가 직접 끈 것과 구분해,
        /// 다시 켤 때 Shims가 끈 경우에만 확장을 되살린다.
        static let finderExtensionDisabledByShim = "nfc.finderExtensionDisabledByShim"
    }

    enum Action {
        static let convert = "convert"
    }

    /// 드롭과 Finder 요청이 겹칠 수 있으므로 진행 중인 작업 수를 센다.
    private var runningBatches = 0
    var isProcessing: Bool { runningBatches > 0 }
    private(set) var lastSummary: NFCBatchSummary?

    func makeMenuView() -> AnyView {
        AnyView(NFCDropView(shim: self))
    }

    func makeSettingsView() -> AnyView {
        AnyView(NFCSettingsView())
    }

    // Finder 우클릭 메뉴는 지금 이 shim만 쓴다. 다른 shim이 메뉴를 추가하면
    // "메뉴를 쓰는 shim이 하나라도 켜져 있으면 확장을 켠다"로 옮겨야 한다.
    func activate() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: SettingsKey.finderExtensionDisabledByShim) else { return }
        defaults.removeObject(forKey: SettingsKey.finderExtensionDisabledByShim)
        FinderExtension.setEnabled(true)
    }

    func deactivate() {
        guard FinderExtension.isEnabled else { return }
        UserDefaults.standard.set(true, forKey: SettingsKey.finderExtensionDisabledByShim)
        FinderExtension.setEnabled(false)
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
