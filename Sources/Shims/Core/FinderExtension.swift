import FinderSync

/// Finder 우클릭 메뉴 확장(ShimsFinderSync)의 켜짐 상태를 다룬다.
///
/// 확장은 본체 설정을 읽을 수 없다 (App Group이 없어서 샌드박스 밖과 저장소를 공유할 수 없음).
/// 그래서 shim을 끄면 메뉴를 숨기는 대신 확장 자체를 끈다.
///
/// 상태 조회와 변경 모두 `pluginkit`을 쓴다. `FIFinderSyncController.isExtensionEnabled`는
/// 확장이 켜져 있어도 false를 돌려줘서(ad-hoc 서명 빌드에서 직접 확인함) 쓰지 않는다.
/// 확장 켜짐 상태를 읽고 바꾸는 쪽. 테스트에서 가짜로 바꿔 끼운다.
@MainActor
protocol FinderExtensionControl: AnyObject {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool)
}

@MainActor
final class LiveFinderExtension: FinderExtensionControl {
    var isEnabled: Bool { FinderExtension.isEnabled }
    func setEnabled(_ enabled: Bool) { FinderExtension.setEnabled(enabled) }
}

/// 아무것도 바꾸지 않는 확장 제어. 테스트 호스트로 뜬 앱이 실제 확장을 끄지 않게 한다.
@MainActor
final class InertFinderExtension: FinderExtensionControl {
    var isEnabled: Bool { false }
    func setEnabled(_ enabled: Bool) {}
}

enum FinderExtension {
    static let bundleID = "io.github.yunkul-lee.shims.FinderSync"

    /// 시스템 설정의 Finder 확장 토글이 켜져 있는지.
    /// `pluginkit -m` 출력 줄 맨 앞의 `+`가 켜짐, `-`가 꺼짐이다.
    static var isEnabled: Bool {
        guard let output = pluginkit(["-m", "-i", bundleID]) else { return false }
        return output.trimmingCharacters(in: .whitespaces).hasPrefix("+")
    }

    /// 확장을 켜거나 끈다. 시스템 설정의 Finder 확장 토글과 같은 효과다.
    static func setEnabled(_ enabled: Bool) {
        _ = pluginkit(["-e", enabled ? "use" : "ignore", "-i", bundleID])
    }

    /// 시스템 설정의 확장 화면을 연다.
    static func showSystemSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }

    /// pluginkit을 실행하고 표준 출력을 돌려준다. 수십 ms 걸리는 짧은 호출이다.
    ///
    /// `waitUntilExit()`는 기다리는 동안 메인 런루프를 돌려서, SwiftUI가 뷰를 갱신하는 도중
    /// (예: `@State` 초기값 계산) 부르면 메뉴 갱신이 끼어들어 SwiftUI가 앱을 중단시킨다.
    /// 그래서 종료 알림을 세마포어로 기다린다. `terminationHandler`는 백그라운드 스레드에서 불린다.
    private static func pluginkit(_ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        exited.wait()
        return String(decoding: data, as: UTF8.self)
    }
}
