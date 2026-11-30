import SwiftUI

struct ZipMenuView: View {
    let shim: ZipShim

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(shim.inProgress.enumerated()), id: \.offset) { _, zipName in
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("압축 중: \(zipName)")
                }
                .font(.caption)
            }
            ForEach(Array(shim.recent.enumerated()), id: \.offset) { _, outcome in
                Label(outcome.notificationText, systemImage: outcome.isSuccess ? "checkmark.circle" : "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(outcome.isSuccess ? Color.secondary : Color.orange)
            }
            if shim.inProgress.isEmpty && shim.recent.isEmpty {
                Text("Finder에서 우클릭 → 윈도우용으로 압축")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension ZipOutcome {
    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }
}

struct ZipSettingsView: View {
    let shim: ZipShim

    var body: some View {
        Text("고른 파일·폴더를 원본 옆에 zip으로 묶습니다. 이름은 NFC로 넣고 .DS_Store, ._*, __MACOSX는 뺍니다.")
            .font(.caption)
            .foregroundStyle(.secondary)
        FinderExtensionRow()
    }
}
