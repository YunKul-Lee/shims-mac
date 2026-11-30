import Foundation
import Testing
@testable import Shims

/// 실제 파일을 만들고, 디스크에 저장된 이름으로 URL을 만들어 판단한다.
struct NFCSelectionTests {
    private let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("NFCSelectionTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    /// POSIX로 만들어 이름의 정규화 형태를 그대로 둔다.
    private func make(_ name: String, directory: Bool = false) -> URL {
        let path = dir.path + "/" + name
        if directory {
            precondition(path.withCString { mkdir($0, 0o755) } == 0, "mkdir failed: \(path)")
        } else {
            let fd = path.withCString { open($0, O_CREAT | O_WRONLY, 0o644) }
            precondition(fd >= 0, "open failed: \(path)")
            close(fd)
        }
        let stored = try! FileManager.default.contentsOfDirectory(atPath: dir.path)
            .first { $0 == name }!
        return dir.appendingPathComponent(stored, isDirectory: false)
    }

    private let nfc = "한글.txt"
    private var nfd: String { nfc.decomposedStringWithCanonicalMapping }

    @Test func hidesWhenAllFilesAreNFC() {
        #expect(!NFCSelection.mayNeedConversion([make(nfc), make("plain.txt")]))
    }

    @Test func showsWhenAnyFileIsNFD() {
        #expect(NFCSelection.mayNeedConversion([make("plain.txt"), make(nfd)]))
    }

    @Test func showsForNFCNamedFolder() {
        // URL에 끝 "/"가 없어도 폴더로 알아봐야 한다.
        #expect(NFCSelection.mayNeedConversion([make("폴더", directory: true)]))
    }

    @Test func showsWhenItemIsMissing() {
        #expect(NFCSelection.mayNeedConversion([dir.appendingPathComponent("없음.txt")]))
    }
}
