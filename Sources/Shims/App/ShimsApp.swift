import SwiftUI

@main
struct ShimsApp: App {
    /// 확장이 보낸 URL을 받으려면 AppDelegate가 필요하므로, 레지스트리도 그쪽이 가진다.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // 드래그 앤 드롭을 받으려면 .menu가 아닌 .window 스타일이어야 한다.
        MenuBarExtra("Shims", systemImage: "wrench.and.screwdriver") {
            MenuContentView()
                .environment(appDelegate.registry)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(appDelegate.registry)
        }
    }
}
