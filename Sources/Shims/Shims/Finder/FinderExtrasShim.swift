import AppKit
import SwiftUI

/// Finder 우클릭에 새 텍스트 파일, 여기서 터미널 열기, 경로 복사를 더하는 shim.
/// 경로 복사는 확장이 직접 처리하고, 나머지 둘은 `shims://finder/…` 요청으로 받는다.
/// docs/specs/finder-extras.md
@MainActor
@Observable
final class FinderExtrasShim: Shim {
    let id = FinderMenuItem.finderShimID
    let name = "Finder 보강"
    let systemImage = "contextualmenu.and.cursorarrow"
    let summary = "Finder 우클릭에 새 텍스트 파일, 여기서 터미널 열기, 경로 복사를 더합니다."
    let usesFinderExtension = true

    enum Action {
        static let newFile = "newFile"
        static let terminal = "terminal"
    }

    static let terminalBundleID = "com.apple.Terminal"

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let reveal: @MainActor (URL) -> Void
    @ObservationIgnored private let openTerminal: @MainActor (URL) async throws -> Void
    @ObservationIgnored private let notify: @MainActor (String) -> Void
    /// 꺼진 항목. 설정 키는 항목의 `stateID`이고 기본값은 켜짐이다.
    private var disabledItems: Set<FinderMenuItem>

    init(
        defaults: UserDefaults = .standard,
        reveal: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) },
        openTerminal: @escaping @MainActor (URL) async throws -> Void = FinderExtrasShim.openInTerminal,
        notify: @escaping @MainActor (String) -> Void = { Notifier.post(title: "Finder 보강", body: $0) }
    ) {
        self.defaults = defaults
        self.reveal = reveal
        self.openTerminal = openTerminal
        self.notify = notify
        disabledItems = Set(FinderMenuItem.finderExtras.filter { defaults.object(forKey: $0.stateID) as? Bool == false })
    }

    var extraStateIDs: [String] {
        FinderMenuItem.finderExtras.filter(isItemEnabled).map(\.stateID)
    }

    func isItemEnabled(_ item: FinderMenuItem) -> Bool {
        !disabledItems.contains(item)
    }

    /// 항목을 켜거나 끈다. 확장에 알리려면 부른 쪽이 `ShimRegistry.broadcastState()`를 부른다.
    func setItem(_ item: FinderMenuItem, enabled: Bool) {
        if enabled { disabledItems.remove(item) } else { disabledItems.insert(item) }
        defaults.set(enabled, forKey: item.stateID)
    }

    func makeMenuView() -> AnyView {
        AnyView(FinderExtrasMenuView())
    }

    func makeSettingsView() -> AnyView {
        AnyView(FinderExtrasSettingsView(shim: self))
    }

    func handle(_ request: ShimURL.Request) -> Bool {
        guard let path = request.paths.first else { return false }
        let item: FinderMenuItem
        switch request.action {
        case Action.newFile: item = .newFile
        case Action.terminal: item = .openTerminal
        default: return false
        }
        guard isItemEnabled(item) else {
            notify("\(item.title) 메뉴가 꺼져 있습니다. Shims 설정에서 켜세요.")
            return true
        }
        if item == .newFile {
            createNewFile(in: path)
        } else {
            openTerminal(at: path)
        }
        return true
    }

    private func createNewFile(in folder: String) {
        do throws(NewFileError) {
            reveal(URL(fileURLWithPath: try NewFileCreator.create(in: folder)))
        } catch {
            notify("새 파일을 만들지 못함: \(error.message)")
        }
    }

    private func openTerminal(at folder: String) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
            notify("터미널을 열지 못함: \(NewFileError.folderMissing.message)")
            return
        }
        let url = URL(fileURLWithPath: folder)
        Task {
            do {
                try await openTerminal(url)
            } catch {
                notify("터미널을 열지 못함: \(error.localizedDescription)")
            }
        }
    }

    /// 기본 터미널로 폴더를 연다. 터미널이 그 폴더에서 새 창을 연다. 자동화 권한은 필요 없다.
    static func openInTerminal(_ url: URL) async throws {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: terminalBundleID) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "터미널 앱을 찾을 수 없음"])
        }
        _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
