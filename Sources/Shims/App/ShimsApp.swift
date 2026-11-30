import SwiftUI

@main
struct ShimsApp: App {
    /// 확장이 보낸 URL을 받으려면 AppDelegate가 필요하므로, 레지스트리도 그쪽이 가진다.
    /// 메뉴바 아이콘과 창도 AppDelegate가 만든다 (MenuBarExtra는 다른 앱을 클릭하면 창을 닫아
    /// Finder에서 끌어다 놓을 수 없다).
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
                .environment(appDelegate.registry)
        }
    }
}
