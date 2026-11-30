import Foundation
import Testing
@testable import Shims

struct UnicodeNormalizationTests {
    @Test func detectsNFDByBytes() {
        let nfc = "한글.txt"
        let nfd = nfc.decomposedStringWithCanonicalMapping
        #expect(nfc == nfd) // Swift ==는 정규화 동등 비교
        #expect(UnicodeNormalization.isNFC(nfc))
        #expect(!UnicodeNormalization.isNFC(nfd))
        #expect(UnicodeNormalization.nfc(nfd).utf8.elementsEqual(nfc.utf8))
    }
}

struct NFCRenamerTests {
    private func storedNames(_ dir: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir)
    }

    @Test func renamesNFDFolderAndChildren() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(atPath: root) }

        let folder = "폴더".decomposedStringWithCanonicalMapping
        let file = "문서.txt".decomposedStringWithCanonicalMapping
        makeDir(root + "/" + folder)
        touch(root + "/" + folder + "/" + file)

        let results = NFCRenamer(recursive: true).process([URL(fileURLWithPath: root + "/" + folder)])

        #expect(results.filter { $0.outcome == .renamed }.count == 2)
        let top = try storedNames(root)
        #expect(top.count == 1 && UnicodeNormalization.isNFC(top[0]))
        let inner = try storedNames(root + "/" + top[0])
        #expect(inner.count == 1 && UnicodeNormalization.isNFC(inner[0]))
    }

    @Test func leavesNFCNamesAlone() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(atPath: root) }
        touch(root + "/이미NFC.txt")

        let results = NFCRenamer().process([URL(fileURLWithPath: root + "/이미NFC.txt")])
        #expect(results == [.init(path: root + "/이미NFC.txt", outcome: .alreadyNFC)])
    }

    @Test func nonRecursiveSkipsChildren() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let folder = "폴더".decomposedStringWithCanonicalMapping
        makeDir(root + "/" + folder)
        touch(root + "/" + folder + "/" + "안쪽".decomposedStringWithCanonicalMapping)

        _ = NFCRenamer(recursive: false).process([URL(fileURLWithPath: root + "/" + folder)])

        let top = try storedNames(root)
        #expect(UnicodeNormalization.isNFC(top[0]))
        let inner = try storedNames(root + "/" + top[0])
        #expect(!UnicodeNormalization.isNFC(inner[0]))
    }
}
