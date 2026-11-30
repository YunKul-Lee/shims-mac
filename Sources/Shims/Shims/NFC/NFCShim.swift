import SwiftUI

/// 한글 파일명 NFD → NFC 변환 shim.
/// 현재 단계: 메뉴바 창에 드래그 앤 드롭.
@MainActor
@Observable
final class NFCShim: Shim {
    let id = "nfc"
    let name = "NFC 파일명"
    let systemImage = "character.textbox"
    let summary = "macOS가 NFD로 저장한 한글 파일명을 윈도우에서도 깨지지 않는 NFC로 바꿉니다."

    enum SettingsKey {
        static let recursive = "nfc.recursive"
    }

    private(set) var isProcessing = false
    private(set) var lastSummary: NFCBatchSummary?

    func makeMenuView() -> AnyView {
        AnyView(NFCDropView(shim: self))
    }

    func makeSettingsView() -> AnyView {
        AnyView(NFCSettingsView())
    }

    func convert(_ urls: [URL]) {
        guard !urls.isEmpty, !isProcessing else { return }
        let renamer = NFCRenamer(
            recursive: UserDefaults.standard.object(forKey: SettingsKey.recursive) as? Bool ?? true
        )
        isProcessing = true
        Task {
            let results = await Task.detached(priority: .userInitiated) {
                renamer.process(urls)
            }.value
            lastSummary = NFCBatchSummary(results: results)
            isProcessing = false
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
}
