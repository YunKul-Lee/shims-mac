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
        for shim in shims where enabledIDs.contains(shim.id) {
            shim.activate()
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

    func binding(for shim: any Shim) -> Binding<Bool> {
        Binding(
            get: { self.isEnabled(shim) },
            set: { self.setEnabled($0, for: shim) }
        )
    }
}
