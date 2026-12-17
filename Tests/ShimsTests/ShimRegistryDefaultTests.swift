import Foundation
import SwiftUI
import Testing
@testable import Shims

@MainActor
private final class NoopFinderExtension: FinderExtensionControl {
    var isEnabled = false
    func setEnabled(_ enabled: Bool) { isEnabled = enabled }
}

@MainActor
private final class FakeShim: Shim {
    let id: String
    let name = "fake"
    let systemImage = "circle"
    let summary = ""
    let enabledByDefault: Bool
    private(set) var activateCount = 0
    private(set) var deactivateCount = 0
    init(_ id: String, enabledByDefault: Bool = true) {
        self.id = id
        self.enabledByDefault = enabledByDefault
    }
    func activate() { activateCount += 1 }
    func deactivate() { deactivateCount += 1 }
    func makeMenuView() -> AnyView { AnyView(EmptyView()) }
    func makeSettingsView() -> AnyView { AnyView(EmptyView()) }
}

@MainActor
struct ShimRegistryDefaultTests {
    private let defaults = UserDefaults(suiteName: "ShimsTests-\(UUID().uuidString)")!

    private func makeRegistry(_ shims: [any Shim]) -> ShimRegistry {
        ShimRegistry(shims: shims, defaults: defaults, finderExtension: NoopFinderExtension(), broadcastState: { _ in })
    }

    @Test func firstLaunchSkipsDefaultOffShims() {
        let registry = makeRegistry([FakeShim("nfc"), FakeShim("backtick", enabledByDefault: false)])
        #expect(registry.enabledIDs == ["nfc"])
    }

    @Test func updateDoesNotEnableNewDefaultOffShim() {
        defaults.set(["nfc"], forKey: "enabledShimIDs")
        defaults.set(["nfc"], forKey: "knownShimIDs")
        let registry = makeRegistry([FakeShim("nfc"), FakeShim("zip"), FakeShim("backtick", enabledByDefault: false)])
        #expect(registry.enabledIDs == ["nfc", "zip"])
        #expect(Set(defaults.stringArray(forKey: "knownShimIDs")!) == ["nfc", "zip", "backtick"])
    }

    @Test func defaultOffShimStaysOffOnNextLaunch() {
        _ = makeRegistry([FakeShim("nfc"), FakeShim("backtick", enabledByDefault: false)])
        let registry = makeRegistry([FakeShim("nfc"), FakeShim("backtick", enabledByDefault: false)])
        #expect(registry.enabledIDs == ["nfc"])
    }

    @Test func defaultOffShimGetsDeactivateAtLaunch() {
        let backtick = FakeShim("backtick", enabledByDefault: false)
        _ = makeRegistry([backtick])
        #expect(backtick.deactivateCount == 1)
        #expect(backtick.activateCount == 0)
    }
}
