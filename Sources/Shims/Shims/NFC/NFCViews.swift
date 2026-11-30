import SwiftUI

struct NFCDropView: View {
    let shim: NFCShim
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            dropZone
            if let summary = shim.lastSummary {
                NFCSummaryView(summary: summary)
            }
        }
    }

    private var dropZone: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(isTargeted ? Color.accentColor.opacity(0.12) : Color.clear)
            .strokeBorder(
                isTargeted ? Color.accentColor : Color.secondary.opacity(0.6),
                style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
            )
            .overlay {
                if shim.isProcessing {
                    ProgressView().controlSize(.small)
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: "arrow.down.doc")
                            .font(.title2)
                        Text("파일·폴더를 여기로 끌어다 놓으세요")
                            .font(.callout)
                    }
                    .foregroundStyle(isTargeted ? Color.accentColor : .secondary)
                }
            }
            .frame(height: 88)
            .contentShape(Rectangle())
            .dropDestination(for: URL.self) { urls, _ in
                shim.convert(urls)
                return true
            } isTargeted: {
                isTargeted = $0
            }
    }
}

struct NFCSummaryView: View {
    let summary: NFCBatchSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("변환 \(summary.renamed) · 이미 NFC \(summary.alreadyNFC)")
                .font(.caption)
            if !summary.forcedNFD.isEmpty {
                warning(
                    "\(summary.forcedNFD.count)개는 볼륨이 NFD로 다시 저장했습니다 (HFS+ 등)",
                    paths: summary.forcedNFD
                )
            }
            if !summary.conflicts.isEmpty {
                warning("\(summary.conflicts.count)개는 같은 NFC 이름이 이미 있어 건너뜀", paths: summary.conflicts)
            }
            if !summary.failures.isEmpty {
                warning(
                    "\(summary.failures.count)개 실패",
                    paths: summary.failures.map { "\($0.path) — \($0.message)" }
                )
            }
        }
    }

    private func warning(_ title: String, paths: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
            ForEach(paths.prefix(3), id: \.self) { path in
                Text((path as NSString).lastPathComponent)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if paths.count > 3 {
                Text("외 \(paths.count - 3)개").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

struct NFCSettingsView: View {
    @AppStorage(NFCShim.SettingsKey.recursive) private var recursive = true
    @State private var isFinderExtensionEnabled = FinderExtension.isEnabled

    var body: some View {
        Toggle("폴더를 넣으면 하위 항목까지 변환", isOn: $recursive)

        LabeledContent("Finder 우클릭 메뉴") {
            HStack {
                Text(isFinderExtensionEnabled ? "켜짐" : "꺼짐")
                    .foregroundStyle(isFinderExtensionEnabled ? Color.secondary : Color.orange)
                Button(isFinderExtensionEnabled ? "확장 설정…" : "켜기…") {
                    // 확장은 시스템 설정에서만 켜고 끌 수 있다.
                    FinderExtension.showSystemSettings()
                }
            }
        }
        // 시스템 설정에서 돌아왔을 때 상태를 갱신한다.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isFinderExtensionEnabled = FinderExtension.isEnabled
        }
    }
}
