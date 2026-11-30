import SwiftUI

/// 등록된 shim 목록과 켜기/끄기 상태를 관리한다.
@MainActor
@Observable
final class ShimRegistry {
    let shims: [any Shim]
    private(set) var enabledIDs: Set<String>

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let finderExtension: any FinderExtensionControl
    private static let enabledKey = "enabledShimIDs"
    /// Shims가 Finder 확장을 껐는지. 사용자가 직접 끈 것과 구분해,
    /// 다시 켤 때 Shims가 끈 경우에만 확장을 되살린다.
    private static let extensionDisabledKey = "finderExtensionDisabledByShims"
    /// NFC shim이 혼자 확장을 관리하던 때의 키. 시작할 때 새 키로 옮긴다.
    private static let legacyExtensionDisabledKey = "nfc.finderExtensionDisabledByShim"

    init(
        shims: [any Shim],
        defaults: UserDefaults = .standard,
        finderExtension: any FinderExtensionControl = LiveFinderExtension()
    ) {
        self.shims = shims
        self.defaults = defaults
        self.finderExtension = finderExtension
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
        if defaults.bool(forKey: Self.legacyExtensionDisabledKey) {
            defaults.set(true, forKey: Self.extensionDisabledKey)
        }
        defaults.removeObject(forKey: Self.legacyExtensionDisabledKey)
        syncFinderExtension()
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
        syncFinderExtension()
    }

    /// 확장은 본체 설정을 읽지 못해서 shim 하나의 메뉴만 숨길 수 없다.
    /// 확장을 쓰는 shim이 하나라도 켜져 있으면 켜 두고, 모두 꺼지면 끈다.
    /// 꺼진 shim의 메뉴를 누르면 `handle(_:)`이 꺼져 있다고 알린다.
    private func syncFinderExtension() {
        let wanted = enabledShims.contains { $0.usesFinderExtension }
        if wanted {
            guard defaults.bool(forKey: Self.extensionDisabledKey) else { return }
            defaults.removeObject(forKey: Self.extensionDisabledKey)
            finderExtension.setEnabled(true)
        } else {
            guard finderExtension.isEnabled else { return }
            defaults.set(true, forKey: Self.extensionDisabledKey)
            finderExtension.setEnabled(false)
        }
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
