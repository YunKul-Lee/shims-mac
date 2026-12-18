import Cocoa
import FinderSync
import os

/// Finder 우클릭 메뉴를 제공하는 확장.
///
/// 샌드박스 안에서 돌기 때문에 파일을 직접 건드리지 않고,
/// 선택된 경로를 `ShimURL`로 본체 앱에 넘긴다 (본체가 꺼져 있으면 실행된다).
final class FinderSync: FIFinderSync {
    private var mountObserver: NSObjectProtocol?
    private var stateObserver: NSObjectProtocol?
    /// 본체가 알려준 켜진 shim. 아직 받지 못했으면 nil이고 메뉴를 모두 보여준다.
    /// 신호 콜백과 메뉴 요청이 다른 스레드에서 올 수 있어 잠금으로 감싼다.
    private let enabledShimIDs = OSAllocatedUnfairLock<Set<String>?>(initialState: nil)

    override init() {
        super.init()
        Self.updateObservedDirectories()
        stateObserver = DistributedNotificationCenter.default().addObserver(
            forName: ShimStateSignal.state, object: nil, queue: .main
        ) { [enabledShimIDs] note in
            let ids = ShimStateSignal.decode(note.object)
            enabledShimIDs.withLock { $0 = ids }
        }
        ShimStateSignal.post(ShimStateSignal.request)
        // 외장 드라이브가 새로 연결되어도 메뉴가 뜨도록 감시 대상을 갱신한다.
        mountObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didMountNotification, object: nil, queue: .main
        ) { _ in
            Self.updateObservedDirectories()
        }
    }

    private static func updateObservedDirectories() {
        var urls: Set<URL> = [URL(fileURLWithPath: "/")]
        if let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]
        ) {
            urls.formUnion(volumes)
        }
        FIFinderSyncController.default().directoryURLs = urls
    }

    /// 확장 번들이 실행될 때의 자리에 아직 있는지.
    ///
    /// 본체 앱을 휴지통에 넣거나 지워도 이미 떠 있는 확장 프로세스는 계속 살아 있어서,
    /// 확인하지 않으면 Finder 메뉴가 남는다 (직접 확인함). 앱을 옮기면 이 경로가 사라진다.
    /// 본체 `.app` 폴더를 감시하는 방법은 샌드박스가 막아서(file-read-data 거부) 쓸 수 없다.
    /// 자기 번들 경로를 `fileExists`로 확인하는 것은 샌드박스 안에서도 동작한다.
    private static var isBundleInPlace: Bool {
        FileManager.default.fileExists(atPath: Bundle.main.bundlePath)
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForItems else { return nil }
        guard Self.isBundleInPlace else {
            // 본체가 지워졌거나 옮겨졌다. 메뉴를 내지 않고 프로세스를 끝낸다.
            // 지워졌으면 등록도 없으므로 Finder가 다시 띄우지 않고,
            // 옮겼으면 다음 요청 때 새 위치의 확장이 뜬다.
            DispatchQueue.main.async { exit(0) }
            return nil
        }
        guard let urls = FIFinderSyncController.default().selectedItemURLs(), !urls.isEmpty else {
            return nil
        }
        // NFC 메뉴는 이미 NFC인 파일만 골랐으면 숨긴다. 꺼진 shim의 메뉴도 숨긴다.
        let items = FinderMenuItem.items(
            target: .selection(singlePlainFolder: false),
            enabledIDs: enabledShimIDs.withLock { $0 },
            mayNeedNFC: NFCSelection.mayNeedConversion(urls)
        ).filter { $0 == .convertToNFC || $0 == .compressForWindows }
        guard !items.isEmpty else { return nil }
        let menu = NSMenu(title: "")
        for item in items {
            menu.addItem(menuItem(for: item))
        }
        return menu
    }

    private func menuItem(for item: FinderMenuItem) -> NSMenuItem {
        let (title, image, action): (String, String, Selector) = switch item {
        case .convertToNFC: ("파일명을 NFC로 바꾸기", "character.textbox", #selector(convertToNFC(_:)))
        case .compressForWindows: ("윈도우용으로 압축", "doc.zipper", #selector(compressForWindows(_:)))
        case .newFile, .openTerminal, .copyPath: fatalError("Task 5에서 연결")
        }
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: "")
        menuItem.image = NSImage(systemSymbolName: image, accessibilityDescription: nil)
        return menuItem
    }

    @objc private func convertToNFC(_ sender: AnyObject?) {
        guard let urls = FIFinderSyncController.default().selectedItemURLs(), !urls.isEmpty else {
            return
        }
        send(ShimURL.Request(shimID: "nfc", action: "convert", paths: urls.map(\.path)))
    }

    @objc private func compressForWindows(_ sender: AnyObject?) {
        guard let urls = FIFinderSyncController.default().selectedItemURLs(), !urls.isEmpty else {
            return
        }
        send(ShimURL.Request(shimID: "zip", action: "compress", paths: urls.map(\.path)))
    }

    private func send(_ request: ShimURL.Request) {
        NSWorkspace.shared.open(request.url)
    }
}
