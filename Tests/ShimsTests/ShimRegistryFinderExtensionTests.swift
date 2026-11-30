import Foundation
import SwiftUI
import Testing
@testable import Shims

@MainActor
private final class FakeFinderExtension: FinderExtensionControl {
    var isEnabled: Bool
    private(set) var setCalls: [Bool] = []
    init(enabled: Bool) { isEnabled = enabled }
    func setEnabled(_ enabled: Bool) {
        setCalls.append(enabled)
        isEnabled = enabled
    }
}

@MainActor
private final class FinderShim: Shim {
    let id: String
    let name = "fake"
    let systemImage = "circle"
    let summary = ""
    let usesFinderExtension = true
    init(id: String) { self.id = id }
    func makeMenuView() -> AnyView { AnyView(EmptyView()) }
    func makeSettingsView() -> AnyView { AnyView(EmptyView()) }
}

@MainActor
struct ShimRegistryFinderExtensionTests {
    private let defaults = UserDefaults(suiteName: "ShimsTests-\(UUID().uuidString)")!
    private let a = FinderShim(id: "a")
    private let b = FinderShim(id: "b")

    private func makeRegistry(_ control: FakeFinderExtension) -> ShimRegistry {
        ShimRegistry(shims: [a, b], defaults: defaults, finderExtension: control)
    }

    @Test func keepsExtensionWhileAnyUserIsOn() {
        let control = FakeFinderExtension(enabled: true)
        let registry = makeRegistry(control)

        registry.setEnabled(false, for: a)

        #expect(control.setCalls.isEmpty)
        #expect(control.isEnabled)
    }

    @Test func disablesWhenAllUsersOff() {
        let control = FakeFinderExtension(enabled: true)
        let registry = makeRegistry(control)

        registry.setEnabled(false, for: a)
        registry.setEnabled(false, for: b)

        #expect(!control.isEnabled)
        #expect(defaults.bool(forKey: "finderExtensionDisabledByShims"))
    }

    @Test func restoresOnlyWhenShimsDisabledIt() {
        let control = FakeFinderExtension(enabled: true)
        let registry = makeRegistry(control)
        registry.setEnabled(false, for: a)
        registry.setEnabled(false, for: b)

        registry.setEnabled(true, for: a)

        #expect(control.isEnabled)
        #expect(!defaults.bool(forKey: "finderExtensionDisabledByShims"))
    }

    @Test func leavesUserDisabledExtensionAlone() {
        let control = FakeFinderExtension(enabled: false)
        let registry = makeRegistry(control)

        registry.setEnabled(false, for: a)
        registry.setEnabled(true, for: a)

        #expect(control.setCalls.isEmpty)
    }

    @Test func migratesLegacyNFCFlag() {
        defaults.set(true, forKey: "nfc.finderExtensionDisabledByShim")
        let control = FakeFinderExtension(enabled: false)

        _ = makeRegistry(control)

        #expect(control.isEnabled)
        #expect(defaults.object(forKey: "nfc.finderExtensionDisabledByShim") == nil)
        #expect(defaults.object(forKey: "finderExtensionDisabledByShims") == nil)
    }
}
