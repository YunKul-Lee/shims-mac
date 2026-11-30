import AppKit
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// 새 shim은 여기에 추가한다.
    let registry = ShimRegistry(shims: [
        NFCShim(),
    ])

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }

    /// 앱 확장이 연 `shims://` URL을 받는다.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            registry.handle(url)
        }
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// 앱이 활성 상태여도 알림 배너를 보여준다.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
