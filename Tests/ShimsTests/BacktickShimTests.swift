import Foundation
import Testing
@testable import Shims

@MainActor
struct BacktickShimTests {
    @Test func activateAppliesAndDeactivateRemoves() throws {
        let f = try InstallerFixture()
        let shim = BacktickShim(installer: f.installer)
        #expect(shim.status == .off)
        #expect(shim.status.settingsText == nil)
        shim.activate()
        #expect(shim.status == .applied)
        #expect(shim.status.menuText == "₩ → ` 켜짐")
        #expect(shim.status.settingsText == "적용됨")
        shim.deactivate()
        #expect(shim.status == .off)
        #expect(!FileManager.default.fileExists(atPath: f.installer.filePath))
    }

    @Test func refusalShowsReason() throws {
        let f = try InstallerFixture()
        makeDir(f.dir)
        writeText(f.installer.filePath, "{ \"₩\" = \"noop:\"; }")
        let shim = BacktickShim(installer: f.installer)
        shim.activate()
        #expect(shim.status == .notApplied(.conflict))
        #expect(shim.status.menuText == "₩ → ` 적용 안 됨")
        #expect(shim.status.settingsText == "적용 안 됨: ₩에 이미 다른 바인딩이 있음")
    }

    @Test func identityAndDefaultOff() throws {
        let shim = BacktickShim(installer: try InstallerFixture().installer)
        #expect(shim.id == "backtick")
        #expect(shim.name == "백틱 고정")
        #expect(!shim.enabledByDefault)
        #expect(!shim.usesFinderExtension)
    }
}
