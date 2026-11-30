import Foundation

/// 본체 → 확장으로 켜진 shim 목록을 알리는 시스템 신호.
///
/// 샌드박스 안의 확장은 본체 설정 파일을 읽지 못하지만 `DistributedNotificationCenter` 신호는 주고받을 수 있다
/// (스파이크로 확인함). 본체와 확장 타깃이 이 파일을 함께 컴파일한다. docs/specs/zip.md
enum ShimStateSignal {
    /// object: 켜진 shim ID를 쉼표로 이은 문자열
    static let state = Notification.Name("io.github.yunkul-lee.shims.state")
    /// 확장이 상태를 달라고 보낸다. 내용 없음
    static let request = Notification.Name("io.github.yunkul-lee.shims.stateRequest")

    static func encode(_ ids: Set<String>) -> String {
        ids.sorted().joined(separator: ",")
    }

    static func decode(_ object: Any?) -> Set<String>? {
        guard let string = object as? String else { return nil }
        return Set(string.split(separator: ",").map(String.init))
    }

    static func post(_ name: Notification.Name, object: String? = nil) {
        DistributedNotificationCenter.default().postNotificationName(
            name, object: object, userInfo: nil, deliverImmediately: true
        )
    }
}

/// Finder 우클릭 메뉴 항목.
enum FinderMenuItem: Equatable {
    case convertToNFC
    case compressForWindows

    var shimID: String {
        switch self {
        case .convertToNFC: "nfc"
        case .compressForWindows: "zip"
        }
    }

    /// 보여줄 항목. `enabledShimIDs`가 nil이면 아직 본체에서 상태를 받지 못한 것이라 모두 보여준다.
    static func items(enabledShimIDs: Set<String>?, mayNeedNFC: Bool) -> [FinderMenuItem] {
        [convertToNFC, compressForWindows].filter { item in
            if item == .convertToNFC && !mayNeedNFC { return false }
            return enabledShimIDs?.contains(item.shimID) ?? true
        }
    }
}
