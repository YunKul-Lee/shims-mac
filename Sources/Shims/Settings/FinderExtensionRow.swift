import SwiftUI

/// Finder 우클릭 메뉴 확장의 켜짐 상태와 시스템 설정 열기 버튼.
/// 확장을 쓰는 shim의 설정 화면이 함께 쓴다.
struct FinderExtensionRow: View {
    @State private var isEnabled = FinderExtension.isEnabled

    var body: some View {
        LabeledContent("Finder 우클릭 메뉴") {
            HStack {
                Text(isEnabled ? "켜짐" : "꺼짐")
                    .foregroundStyle(isEnabled ? Color.secondary : Color.orange)
                Button(isEnabled ? "확장 설정…" : "켜기…") {
                    // 확장은 시스템 설정에서만 켜고 끌 수 있다.
                    FinderExtension.showSystemSettings()
                }
            }
        }
        // 시스템 설정에서 돌아왔을 때 상태를 갱신한다.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isEnabled = FinderExtension.isEnabled
        }
    }
}
