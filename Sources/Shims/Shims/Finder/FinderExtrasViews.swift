import SwiftUI

struct FinderExtrasMenuView: View {
    var body: some View {
        Text("Finder 우클릭 → 새 텍스트 파일 · 여기서 터미널 열기 · 경로 복사")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FinderExtrasSettingsView: View {
    let shim: FinderExtrasShim
    @Environment(ShimRegistry.self) private var registry

    var body: some View {
        ForEach(FinderMenuItem.finderExtras, id: \.stateID) { item in
            Toggle(item.title, isOn: Binding(
                get: { shim.isItemEnabled(item) },
                set: {
                    shim.setItem(item, enabled: $0)
                    registry.broadcastState()
                }
            ))
        }
        Text("새 텍스트 파일은 만든 뒤 선택되므로 Return을 눌러 이름을 바꿉니다. 터미널은 기본 터미널 앱으로 엽니다.")
            .font(.caption)
            .foregroundStyle(.secondary)
        FinderExtensionRow()
    }
}
