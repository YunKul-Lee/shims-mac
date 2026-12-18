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
    /// 마지막으로 연 메뉴의 대상. 빈 곳 우클릭이어도 Finder에 이전 선택이 남아 있을 수 있어서,
    /// 누를 때 다시 묻지 않고 메뉴를 만들 때 정한 대상을 쓴다.
    private let menuContext = OSAllocatedUnfairLock<(folder: URL?, copyURLs: [URL])>(initialState: (nil, []))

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
        guard menuKind == .contextualMenuForItems || menuKind == .contextualMenuForContainer else { return nil }
        guard Self.isBundleInPlace else {
            // 본체가 지워졌거나 옮겨졌다. 메뉴를 내지 않고 프로세스를 끝낸다.
            // 지워졌으면 등록도 없으므로 Finder가 다시 띄우지 않고,
            // 옮겼으면 다음 요청 때 새 위치의 확장이 뜬다.
            DispatchQueue.main.async { exit(0) }
            return nil
        }
        let controller = FIFinderSyncController.default()
        let target: FinderMenuTarget
        var mayNeedNFC = false
        if menuKind == .contextualMenuForContainer {
            // 최근 항목·검색 결과처럼 대상 폴더를 알 수 없으면 메뉴를 내지 않는다.
            guard let folder = controller.targetedURL() else { return nil }
            target = .container
            menuContext.withLock { $0 = (folder, [folder]) }
        } else {
            guard let urls = controller.selectedItemURLs(), !urls.isEmpty else { return nil }
            let singleFolder = urls.count == 1 && FinderPaths.isPlainFolder(urls[0])
            target = .selection(singlePlainFolder: singleFolder)
            mayNeedNFC = NFCSelection.mayNeedConversion(urls)
            menuContext.withLock { $0 = (singleFolder ? urls[0] : nil, urls) }
        }
        // NFC 메뉴는 이미 NFC인 파일만 골랐으면 숨긴다. 꺼진 shim·항목의 메뉴도 숨긴다.
        let items = FinderMenuItem.items(
            target: target,
            enabledIDs: enabledShimIDs.withLock { $0 },
            mayNeedNFC: mayNeedNFC
        )
        guard !items.isEmpty else { return nil }
        let menu = NSMenu(title: "")
        for item in items {
            menu.addItem(menuItem(for: item))
        }
        return menu
    }

    private func menuItem(for item: FinderMenuItem) -> NSMenuItem {
        let (image, action): (String, Selector) = switch item {
        case .convertToNFC: ("character.textbox", #selector(convertToNFC(_:)))
        case .compressForWindows: ("doc.zipper", #selector(compressForWindows(_:)))
        case .newFile: ("doc.badge.plus", #selector(newFile(_:)))
        case .openTerminal: ("terminal", #selector(openTerminal(_:)))
        case .copyPath: ("doc.on.clipboard", #selector(copyPath(_:)))
        }
        let menuItem = NSMenuItem(title: item.title, action: action, keyEquivalent: "")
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

    @objc private func newFile(_ sender: AnyObject?) {
        guard let folder = menuContext.withLock({ $0.folder }) else { return }
        send(ShimURL.Request(shimID: FinderMenuItem.finderShimID, action: "newFile", paths: [folder.path]))
    }

    @objc private func openTerminal(_ sender: AnyObject?) {
        guard let folder = menuContext.withLock({ $0.folder }) else { return }
        send(ShimURL.Request(shimID: FinderMenuItem.finderShimID, action: "terminal", paths: [folder.path]))
    }

    /// 본체를 거치지 않고 바로 클립보드에 넣는다. 본체가 꺼져 있어도 누르자마자 붙여 넣을 수 있다.
    @objc private func copyPath(_ sender: AnyObject?) {
        let urls = menuContext.withLock { $0.copyURLs }
        guard !urls.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(FinderPaths.copyString(urls.map(\.path)), forType: .string)
    }

    private func send(_ request: ShimURL.Request) {
        NSWorkspace.shared.open(request.url)
    }
}
