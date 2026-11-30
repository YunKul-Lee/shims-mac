import SwiftUI

/// 등록된 shim 목록과 켜기/끄기 상태를 관리한다.
@MainActor
@Observable
final class ShimRegistry {
    let shims: [any Shim]
    private(set) var enabledIDs: Set<String>

    @ObservationIgnored private let defaults: UserDefaults
    private static let enabledKey = "enabledShimIDs"

    init(shims: [any Shim], defaults: UserDefaults = .standard) {
        self.shims = shims
        self.defaults = defaults
        if let saved = defaults.stringArray(forKey: Self.enabledKey) {
            enabledIDs = Set(saved)
        } else {
            // 처음 실행하면 모두 켠다.
            enabledIDs = Set(shims.map(\.id))
        }
        // 앱이 꺼져 있는 동안 바깥 상태(예: 시스템 설정의 확장 토글)가 바뀌었을 수 있으므로
        // 시작할 때 꺼진 shim에도 deactivate()를 불러 상태를 맞춘다.
        for shim in shims {
            if enabledIDs.contains(shim.id) {
                shim.activate()
            } else {
                shim.deactivate()
            }
        }
    }

    var enabledShims: [any Shim] {
        shims.filter { enabledIDs.contains($0.id) }
    }

    func isEnabled(_ shim: any Shim) -> Bool {
        enabledIDs.contains(shim.id)
    }

    func setEnabled(_ enabled: Bool, for shim: any Shim) {
        guard enabled != isEnabled(shim) else { return }
        if enabled {
            enabledIDs.insert(shim.id)
            shim.activate()
        } else {
            enabledIDs.remove(shim.id)
            shim.deactivate()
        }
        defaults.set(enabledIDs.sorted(), forKey: Self.enabledKey)
    }

    /// `shims://<shimID>/<action>` URL을 해당 shim에 넘긴다.
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard let request = ShimURL.Request(url),
              let shim = shims.first(where: { $0.id == request.shimID })
        else { return false }
        guard isEnabled(shim) else {
            Notifier.post(title: shim.name, body: "이 shim이 꺼져 있습니다. Shims 설정에서 켜세요.")
            return false
        }
        return shim.handle(request)
    }

    func binding(for shim: any Shim) -> Binding<Bool> {
        Binding(
            get: { self.isEnabled(shim) },
            set: { self.setEnabled($0, for: shim) }
        )
    }
}
