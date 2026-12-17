import SwiftUI

/// 백틱 고정이 지금 적용됐는지.
enum BacktickStatus: Equatable {
    case off
    case applied
    case notApplied(BacktickError)

    var menuText: String {
        switch self {
        case .applied: "₩ → ` 켜짐"
        case .off, .notApplied: "₩ → ` 적용 안 됨"
        }
    }

    /// 설정 화면의 상태 문구. 꺼져 있으면 nil.
    var settingsText: String? {
        switch self {
        case .off: nil
        case .applied: "적용됨"
        case .notApplied(let error): "적용 안 됨: \(error.message)"
        }
    }
}

/// 한글 입력 상태에서 ₩ 키로 `를 입력하게 하는 shim.
/// `~/Library/KeyBindings/DefaultKeyBinding.dict`에 표시된 한 줄을 넣고 뺀다. docs/specs/backtick.md
@MainActor
@Observable
final class BacktickShim: Shim {
    let id = "backtick"
    let name = "백틱 고정"
    let systemImage = "chevron.left.forwardslash.chevron.right"
    let summary = "한글 입력 중에도 ₩ 키로 백틱(`)을 입력합니다."
    /// 켜면 시스템 전체에서 ₩ 입력이 막히므로 사용자가 직접 켠다.
    let enabledByDefault = false

    @ObservationIgnored let installer: BacktickInstaller
    private(set) var status: BacktickStatus = .off

    init(installer: BacktickInstaller = BacktickInstaller()) {
        self.installer = installer
    }

    func activate() {
        do throws(BacktickError) {
            try installer.install()
            status = .applied
        } catch {
            status = .notApplied(error)
        }
    }

    func deactivate() {
        do throws(BacktickError) {
            try installer.uninstall()
            status = .off
        } catch {
            status = .notApplied(error)
        }
    }

    func makeMenuView() -> AnyView {
        AnyView(BacktickMenuView(shim: self))
    }

    func makeSettingsView() -> AnyView {
        AnyView(BacktickSettingsView(shim: self))
    }
}
