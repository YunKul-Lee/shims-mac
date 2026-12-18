import Foundation
import Testing
@testable import Shims

@MainActor
private final class Log {
    var revealed: [URL] = []
    var terminals: [URL] = []
    var notes: [String] = []
}

@MainActor
struct FinderExtrasShimTests {
    private let defaults = UserDefaults(suiteName: "ShimsTests-\(UUID().uuidString)")!
    private let log = Log()

    private func makeShim(terminalError: (any Error)? = nil) -> FinderExtrasShim {
        FinderExtrasShim(
            defaults: defaults,
            reveal: { [log] in log.revealed.append($0) },
            openTerminal: { [log] url in
                if let terminalError { throw terminalError }
                log.terminals.append(url)
            },
            notify: { [log] in log.notes.append($0) }
        )
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() {
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test func newFileRequestCreatesAndReveals() throws {
        let root = try makeTempDir()
        let shim = makeShim()
        #expect(shim.handle(ShimURL.Request(shimID: "finder", action: "newFile", paths: [root])))
        #expect(log.revealed == [URL(fileURLWithPath: root + "/새 텍스트 파일.txt")])
        #expect(log.notes.isEmpty)
    }

    @Test func newFileFailureNotifies() {
        _ = makeShim().handle(ShimURL.Request(shimID: "finder", action: "newFile", paths: ["/nonexistent-\(UUID())"]))
        #expect(log.notes == ["새 파일을 만들지 못함: 폴더를 찾을 수 없음"])
        #expect(log.revealed.isEmpty)
    }

    @Test func terminalRequestOpensFolder() async throws {
        let root = try makeTempDir()
        #expect(makeShim().handle(ShimURL.Request(shimID: "finder", action: "terminal", paths: [root])))
        try await waitFor { !log.terminals.isEmpty }
        #expect(log.terminals == [URL(fileURLWithPath: root)])
        #expect(log.notes.isEmpty)
    }

    @Test func terminalOnMissingFolderFails() async throws {
        _ = makeShim().handle(ShimURL.Request(shimID: "finder", action: "terminal", paths: ["/nonexistent-\(UUID())"]))
        try await Task.sleep(for: .milliseconds(100))
        #expect(log.notes == ["터미널을 열지 못함: 폴더를 찾을 수 없음"])
        #expect(log.terminals.isEmpty)
    }

    @Test func terminalOpenErrorNotifies() async throws {
        let root = try makeTempDir()
        let error = NSError(domain: "t", code: 1, userInfo: [NSLocalizedDescriptionKey: "앱 없음"])
        _ = makeShim(terminalError: error).handle(ShimURL.Request(shimID: "finder", action: "terminal", paths: [root]))
        try await waitFor { !log.notes.isEmpty }
        #expect(log.notes == ["터미널을 열지 못함: 앱 없음"])
    }

    @Test func disabledItemRequestIsRefused() throws {
        let root = try makeTempDir()
        let shim = makeShim()
        shim.setItem(.newFile, enabled: false)
        #expect(shim.handle(ShimURL.Request(shimID: "finder", action: "newFile", paths: [root])))
        #expect(log.notes == ["새 텍스트 파일 메뉴가 꺼져 있습니다. Shims 설정에서 켜세요."])
        #expect(!FileManager.default.fileExists(atPath: root + "/새 텍스트 파일.txt"))
    }

    @Test func extraStateIDsFollowToggles() {
        let shim = makeShim()
        #expect(shim.extraStateIDs == ["finder.newFile", "finder.terminal", "finder.copyPath"])
        shim.setItem(.openTerminal, enabled: false)
        #expect(shim.extraStateIDs == ["finder.newFile", "finder.copyPath"])
        #expect(!shim.isItemEnabled(.openTerminal))
        #expect(defaults.object(forKey: "finder.terminal") as? Bool == false)
    }

    @Test func identity() {
        let shim = makeShim()
        #expect(shim.id == "finder")
        #expect(shim.name == "Finder 확장")
        #expect(shim.usesFinderExtension)
        #expect(shim.enabledByDefault)
    }

    @Test func ignoresUnknownActionAndMissingPath() {
        let shim = makeShim()
        #expect(!shim.handle(ShimURL.Request(shimID: "finder", action: "x", paths: ["/tmp"])))
        #expect(!shim.handle(ShimURL.Request(shimID: "finder", action: "newFile", paths: [])))
    }
}
