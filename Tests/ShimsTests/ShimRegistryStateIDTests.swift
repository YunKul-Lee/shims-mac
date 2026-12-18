import Foundation
import SwiftUI
import Testing
@testable import Shims

@MainActor
private final class StateFakeShim: Shim {
    let id: String
    let name = "fake"
    let systemImage = "circle"
    let summary = ""
    var extra: [String]
    var extraStateIDs: [String] { extra }
    init(_ id: String, extra: [String] = []) {
        self.id = id
        self.extra = extra
    }
    func makeMenuView() -> AnyView { AnyView(EmptyView()) }
    func makeSettingsView() -> AnyView { AnyView(EmptyView()) }
}

@MainActor
private final class Recorder {
    var sent: [Set<String>] = []
}

@MainActor
struct ShimRegistryStateIDTests {
    private let defaults = UserDefaults(suiteName: "ShimsTests-\(UUID().uuidString)")!
    private let recorder = Recorder()

    private func makeRegistry(_ shims: [any Shim]) -> ShimRegistry {
        ShimRegistry(shims: shims, defaults: defaults, finderExtension: InertFinderExtension(),
                     broadcastState: { [recorder] in recorder.sent.append($0) })
    }

    @Test func broadcastIncludesExtraIDsOfEnabledShims() {
        let finder = StateFakeShim("finder", extra: ["finder.copyPath"])
        let registry = makeRegistry([StateFakeShim("nfc"), finder])
        #expect(recorder.sent.last == ["nfc", "finder", "finder.copyPath"])
        registry.setEnabled(false, for: finder)
        #expect(recorder.sent.last == ["nfc"])
    }

    @Test func rebroadcastPicksUpChangedExtraIDs() {
        let finder = StateFakeShim("finder")
        let registry = makeRegistry([finder])
        finder.extra = ["finder.newFile"]
        registry.broadcastState()
        #expect(recorder.sent.last == ["finder", "finder.newFile"])
    }
}
