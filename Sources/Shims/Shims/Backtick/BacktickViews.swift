import AppKit
import SwiftUI

struct BacktickMenuView: View {
    let shim: BacktickShim

    var body: some View {
        Text(shim.status.menuText)
            .font(.caption)
            .foregroundStyle(shim.status == .applied ? Color.secondary : Color.orange)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BacktickSettingsView: View {
    let shim: BacktickShim

    var body: some View {
        if let text = shim.status.settingsText {
            Label(text, systemImage: shim.status == .applied ? "checkmark.circle" : "exclamationmark.triangle")
                .foregroundStyle(shim.status == .applied ? Color.primary : Color.orange)
        }
        VStack(alignment: .leading, spacing: 2) {
            Text("이미 열려 있는 앱은 다시 실행해야 적용됩니다")
            Text("켜 둔 동안 ₩를 입력할 수 없습니다")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        Button("파일 위치 열기", action: revealFile)
    }

    private func revealFile() {
        let fileManager = FileManager.default
        let file = shim.installer.filePath
        let directory = shim.installer.directory
        if fileManager.fileExists(atPath: file) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file)])
        } else if fileManager.fileExists(atPath: directory) {
            NSWorkspace.shared.open(URL(fileURLWithPath: directory))
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: (directory as NSString).deletingLastPathComponent))
        }
    }
}
