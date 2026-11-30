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
        ShimRegistry(shims: [a, b], defaults: defaults, finderExtension: control, broadcastState: { _ in })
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

    // 리뷰 I1: 업데이트로 새 shim이 생기면 기존 사용자에게도 켜진 채로 나온다
    @Test func newShimStartsEnabledForExistingUsers() {
        defaults.set(["nfc"], forKey: "enabledShimIDs")
        let nfc = FinderShim(id: "nfc")
        let zip = FinderShim(id: "zip")

        let registry = ShimRegistry(shims: [nfc, zip], defaults: defaults, finderExtension: FakeFinderExtension(enabled: true), broadcastState: { _ in })

        #expect(registry.isEnabled(zip))
        #expect(registry.isEnabled(nfc))
    }

    @Test func keepsUserDisabledShimOff() {
        defaults.set([String](), forKey: "enabledShimIDs")
        let nfc = FinderShim(id: "nfc")
        let zip = FinderShim(id: "zip")
        _ = ShimRegistry(shims: [nfc, zip], defaults: defaults, finderExtension: FakeFinderExtension(enabled: true), broadcastState: { _ in })

        // 다시 시작해도 사용자가 끈 nfc는 꺼진 채, 새로 생긴 zip은 첫 실행에서 켜진 뒤 그대로
        let registry = ShimRegistry(shims: [nfc, zip], defaults: defaults, finderExtension: FakeFinderExtension(enabled: true), broadcastState: { _ in })
        #expect(!registry.isEnabled(nfc))
        #expect(registry.isEnabled(zip))

        registry.setEnabled(false, for: zip)
        let again = ShimRegistry(shims: [nfc, zip], defaults: defaults, finderExtension: FakeFinderExtension(enabled: true), broadcastState: { _ in })
        #expect(!again.isEnabled(zip))
    }

    @Test func broadcastsStateOnLaunchAndToggle() {
        var sent: [Set<String>] = []
        let registry = ShimRegistry(
            shims: [a, b], defaults: defaults, finderExtension: FakeFinderExtension(enabled: true),
            broadcastState: { sent.append($0) }
        )
        #expect(sent == [["a", "b"]])

        registry.setEnabled(false, for: a)
        #expect(sent.last == ["b"])

        registry.broadcastState()
        #expect(sent.count == 3)
    }
}
