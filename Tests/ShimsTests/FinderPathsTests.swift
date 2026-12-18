import Foundation
import Testing
@testable import Shims

struct FinderPathsTests {
    @Test func copyPathJoinsWithNewline() {
        #expect(FinderPaths.copyString(["/a/b c", "/d"]) == "/a/b c\n/d")
        #expect(FinderPaths.copyString(["/a"]) == "/a")
    }

    @Test func copyPathIsNFC() {
        let result = FinderPaths.copyString([nfd("/Users/x/한글 폴더/보고서.txt")])
        #expect(UnicodeNormalization.isNFC(result))
        #expect(Array(result.utf8) == Array("/Users/x/한글 폴더/보고서.txt".precomposedStringWithCanonicalMapping.utf8))
    }

    @Test func plainFolderDetection() throws {
        let root = try makeTempDir()
        makeDir(root + "/폴더")
        makeDir(root + "/App.app")
        touch(root + "/a.txt")
        #expect(FinderPaths.isPlainFolder(URL(fileURLWithPath: root + "/폴더")))
        #expect(!FinderPaths.isPlainFolder(URL(fileURLWithPath: root + "/App.app")))
        #expect(!FinderPaths.isPlainFolder(URL(fileURLWithPath: root + "/a.txt")))
        #expect(!FinderPaths.isPlainFolder(URL(fileURLWithPath: root + "/없음")))
    }
}
