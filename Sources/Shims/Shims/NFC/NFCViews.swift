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
            NFCWatchStatusView(shim: shim)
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
    let shim: NFCShim
    @AppStorage(NFCShim.SettingsKey.recursive) private var recursive = true
    @State private var isFinderExtensionEnabled = FinderExtension.isEnabled

    var body: some View {
        Toggle("폴더를 넣으면 하위 항목까지 변환", isOn: $recursive)

        LabeledContent("감시 폴더") {
            Button("추가…", action: addFolders)
        }
        ForEach(shim.watchedFolders, id: \.self) { path in
            HStack {
                Label((path as NSString).abbreviatingWithTildeInPath, systemImage: "folder")
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("빼기", systemImage: "minus.circle") { shim.removeWatchedFolder(path) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
        if !shim.watchedFolders.isEmpty {
            Text("하위 폴더까지 감시합니다. 파일 크기가 2초 동안 그대로면 쓰기가 끝난 것으로 보고 바꿉니다.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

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

    private func addFolders() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "감시"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            let path = url.path
            if NFCShim.isCloudSynced(path), !confirmCloudFolder(path) { continue }
            shim.addWatchedFolder(path)
        }
    }

    private func confirmCloudFolder(_ path: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = "클라우드 동기화 폴더입니다"
        alert.informativeText = """
            \((path as NSString).abbreviatingWithTildeInPath)

            다른 기기가 NFD 이름으로 다시 올리면 변환과 동기화가 반복되거나 \
            충돌 사본이 생길 수 있습니다. 그래도 감시할까요?
            """
        alert.addButton(withTitle: "감시")
        alert.addButton(withTitle: "취소")
        return alert.runModal() == .alertFirstButtonReturn
    }
}

/// 메뉴바 창에 감시 폴더 상태와 최근 결과를 보여준다.
struct NFCWatchStatusView: View {
    let shim: NFCShim

    var body: some View {
        if !shim.watchedFolders.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Label(
                    "감시 폴더 \(shim.watchedFolders.count)개 · 변환 \(shim.watchRenamedCount)개",
                    systemImage: "eye"
                )
                .font(.caption)
                ForEach(Array(shim.recentWatchResults.prefix(3).enumerated()), id: \.offset) { _, result in
                    HStack(spacing: 4) {
                        Image(systemName: result.outcome == .renamed ? "checkmark" : "exclamationmark.triangle")
                            .foregroundStyle(result.outcome == .renamed ? Color.secondary : Color.orange)
                        Text((result.path as NSString).lastPathComponent)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }
}
