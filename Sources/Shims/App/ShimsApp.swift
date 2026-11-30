import SwiftUI

@main
struct ShimsApp: App {
    /// 새 shim은 여기에 추가한다.
    @State private var registry = ShimRegistry(shims: [
        NFCShim(),
    ])

    var body: some Scene {
        // 드래그 앤 드롭을 받으려면 .menu가 아닌 .window 스타일이어야 한다.
        MenuBarExtra("Shims", systemImage: "wrench.and.screwdriver") {
            MenuContentView()
                .environment(registry)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(registry)
        }
    }
}
