import SwiftUI

/// 메뉴바 아이콘을 눌렀을 때 뜨는 창. 켜진 shim만 표시한다.
struct MenuContentView: View {
    @Environment(ShimRegistry.self) private var registry
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let enabled = registry.enabledShims
            if enabled.isEmpty {
                Text("켜진 shim이 없습니다.\n설정에서 사용할 shim을 켜세요.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(enabled, id: \.id) { shim in
                    VStack(alignment: .leading, spacing: 6) {
                        Label(shim.name, systemImage: shim.systemImage)
                            .font(.headline)
                        shim.makeMenuView()
                    }
                }
            }

            Divider()

            HStack {
                Button("설정…") {
                    openSettings()
                    // LSUIElement 앱은 활성화하지 않으면 설정 창이 다른 창 뒤에 뜬다.
                    NSApp.activate()
                }
                .keyboardShortcut(",")
                Spacer()
                Button("종료") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding()
        .frame(width: 300)
    }
}
