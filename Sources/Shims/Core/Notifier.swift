import Foundation
import UserNotifications

/// shim이 메뉴바 창 밖(예: Finder 우클릭)에서 일했을 때 결과를 알린다.
/// 처음 알림을 보낼 때 권한을 요청한다.
enum Notifier {
    static func post(title: String, body: String) {
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert])) == true else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            try? await center.add(
                UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            )
        }
    }
}
