import Foundation
import Testing
@testable import Shims

@MainActor
struct AppDelegateShimsTests {
    private let testEnvironment = ["XCTestConfigurationFilePath": "/x"]

    /// 테스트를 돌리면 실제 앱이 테스트 호스트로 뜬다. 이때 레지스트리가 shim을 켜거나
    /// Finder 확장·실제 설정을 건드리면 사용자 환경이 바뀐다.
    @Test func testHostRegistryIsInert() {
        let registry = AppDelegate.makeRegistry(environment: testEnvironment)
        #expect(registry.shims.isEmpty)
        #expect(registry.finderExtension is InertFinderExtension)
        #expect(registry.defaults !== UserDefaults.standard)
    }

    @Test func allShimsInNormalLaunch() {
        #expect(AppDelegate.makeShims().map(\.id) == ["nfc", "zip", "finder", "backtick"])
    }
}
