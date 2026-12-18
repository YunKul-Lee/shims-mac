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

/// Finder 우클릭 메뉴가 열린 곳.
enum FinderMenuTarget: Equatable {
    /// 폴더 창의 빈 곳
    case container
    /// 파일·폴더를 골라 우클릭. `singlePlainFolder`는 패키지가 아닌 폴더 하나만 골랐는지.
    case selection(singlePlainFolder: Bool)
}

/// Finder 우클릭 메뉴 항목.
enum FinderMenuItem: Equatable, CaseIterable {
    case convertToNFC
    case compressForWindows
    case newFile
    case openTerminal
    case copyPath

    /// Finder 보강 shim의 ID. 이 shim의 항목은 shim ID와 항목 ID가 모두 켜져 있어야 보인다.
    static let finderShimID = "finder"

    /// 상태 신호에 담기는 ID. NFC·Zip은 shim ID, Finder 보강 항목은 `finder.<항목>`.
    var stateID: String {
        switch self {
        case .convertToNFC: "nfc"
        case .compressForWindows: "zip"
        case .newFile: "finder.newFile"
        case .openTerminal: "finder.terminal"
        case .copyPath: "finder.copyPath"
        }
    }

    /// 메뉴와 설정 화면에 보이는 이름
    var title: String {
        switch self {
        case .convertToNFC: "파일명을 NFC로 바꾸기"
        case .compressForWindows: "윈도우용으로 압축"
        case .newFile: "새 텍스트 파일"
        case .openTerminal: "여기서 터미널 열기"
        case .copyPath: "경로 복사"
        }
    }

    /// Finder 보강 shim의 항목
    static let finderExtras: [FinderMenuItem] = [.newFile, .openTerminal, .copyPath]

    var isFinderExtra: Bool {
        switch self {
        case .newFile, .openTerminal, .copyPath: true
        case .convertToNFC, .compressForWindows: false
        }
    }

    /// 보여줄 항목. `enabledIDs`가 nil이면 아직 본체에서 상태를 받지 못한 것이라 모두 보여준다.
    /// docs/specs/finder-extras.md "메뉴가 나오는 곳"
    static func items(target: FinderMenuTarget, enabledIDs: Set<String>?, mayNeedNFC: Bool) -> [FinderMenuItem] {
        allCases.filter { item in
            switch (target, item) {
            case (.container, .convertToNFC), (.container, .compressForWindows): return false
            case (.selection(singlePlainFolder: false), .newFile),
                 (.selection(singlePlainFolder: false), .openTerminal): return false
            default: break
            }
            if item == .convertToNFC && !mayNeedNFC { return false }
            guard let enabledIDs else { return true }
            if item.isFinderExtra && !enabledIDs.contains(finderShimID) { return false }
            return enabledIDs.contains(item.stateID)
        }
    }
}
