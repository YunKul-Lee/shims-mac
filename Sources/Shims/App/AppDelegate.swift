import AppKit
import SwiftUI
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let registry = makeRegistry(environment: ProcessInfo.processInfo.environment)

    /// 단위 테스트는 이 앱을 테스트 호스트로 띄운다. 그때는 shim 없이, 실제 설정·Finder 확장·
    /// 상태 신호를 건드리지 않는 레지스트리를 만든다. 그러지 않으면 켜진 shim이 실제 홈 폴더
    /// (예: DefaultKeyBinding.dict)를 고치고, 빈 목록을 본 레지스트리가 Finder 확장을 끈다.
    static func makeRegistry(environment: [String: String]) -> ShimRegistry {
        guard environment["XCTestConfigurationFilePath"] != nil else {
            return ShimRegistry(shims: makeShims())
        }
        return ShimRegistry(
            shims: [],
            defaults: UserDefaults(suiteName: "io.github.yunkul-lee.shims.testhost")!,
            finderExtension: InertFinderExtension(),
            broadcastState: { _ in }
        )
    }

    /// 새 shim은 여기에 추가한다.
    static func makeShims() -> [any Shim] {
        [
            NFCShim(),
            ZipShim(),
            FinderExtrasShim(),
            BacktickShim(),
        ]
    }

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
