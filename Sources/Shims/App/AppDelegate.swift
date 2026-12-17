import AppKit
import SwiftUI
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// 새 shim은 여기에 추가한다.
    let registry = ShimRegistry(shims: [
        NFCShim(),
        ZipShim(),
        BacktickShim(),
    ])

    private var statusItem: NSStatusItem!
    private var popover: NSPopover!

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        // Finder 확장이 뜰 때 켜진 shim 목록을 묻는다.
        DistributedNotificationCenter.default().addObserver(
            forName: ShimStateSignal.request, object: nil, queue: .main
        ) { [registry] _ in
            MainActor.assumeIsolated { registry.broadcastState() }
        }

        // 다른 앱을 클릭해도 닫히지 않아야 Finder에서 파일을 끌어올 수 있다.
        // 아이콘을 다시 누르거나 Esc로 닫는다.
        popover = NSPopover()
        popover.behavior = .applicationDefined
        let hosting = NSHostingController(rootView: MenuContentView().environment(registry))
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(
            systemSymbolName: "bandage", accessibilityDescription: "Shims"
        )
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover(_:))
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            // 키 창이 되어야 Esc가 동작한다.
            NSApp.activate()
            popover.contentViewController?.view.window?.makeKey()
        }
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
