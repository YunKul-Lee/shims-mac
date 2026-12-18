import SwiftUI

/// 모든 shim이 따르는 공통 프로토콜.
///
/// 켜기/끄기 상태는 `ShimRegistry`가 저장하고, 상태가 바뀔 때
/// `activate()` / `deactivate()`를 호출한다. 감시 폴더처럼 백그라운드 작업이
/// 필요한 shim은 여기서 시작·정리한다.
/// 앱을 시작할 때도 상태에 따라 둘 중 하나가 불리므로, 여러 번 불려도 안전해야 한다.
@MainActor
protocol Shim: AnyObject, Identifiable where ID == String {
    /// 설정 저장에 쓰이는 고정 식별자. 한 번 정하면 바꾸지 않는다.
    var id: String { get }
    var name: String { get }
    /// SF Symbols 이름
    var systemImage: String { get }
    /// 설정 화면에 표시할 한 줄 설명
    var summary: String { get }

    /// Finder 우클릭 메뉴(ShimsFinderSync 확장)를 쓰는지. 이런 shim이 모두 꺼지면
    /// `ShimRegistry`가 확장을 끈다.
    var usesFinderExtension: Bool { get }

    /// 처음 실행하거나 업데이트로 새로 생겼을 때 켜 둘지. 시스템 전체 동작을 바꾸는
    /// shim(예: 백틱 고정)은 false로 두어 사용자가 직접 켜게 한다.
    var enabledByDefault: Bool { get }

    /// shim이 켜져 있을 때 상태 신호에 함께 보낼 ID. Finder 확장이 항목별 메뉴를 숨기는 데 쓴다
    /// (예: Finder 보강의 `finder.copyPath`). 값이 바뀌면 `ShimRegistry.broadcastState()`를 다시 부른다.
    var extraStateIDs: [String] { get }

    func activate()
    func deactivate()

    /// 메뉴바 메뉴에 표시할 뷰 (켜진 shim만 표시된다)
    func makeMenuView() -> AnyView
    /// 설정 화면의 상세 영역에 표시할 뷰
    func makeSettingsView() -> AnyView

    /// 앱 확장 등에서 온 `shims://<id>/…` 요청을 처리한다. 처리했으면 true.
    /// 꺼진 shim에는 호출되지 않는다.
    func handle(_ request: ShimURL.Request) -> Bool
}

extension Shim {
    var usesFinderExtension: Bool { false }
    var enabledByDefault: Bool { true }
    var extraStateIDs: [String] { [] }
    func activate() {}
    func deactivate() {}
    func handle(_ request: ShimURL.Request) -> Bool { false }
}
