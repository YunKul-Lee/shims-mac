import Foundation
import Testing
@testable import Shims

struct ZipCollectorTests {
    private func paths(_ collection: ZipCollection) -> [String] {
        collection.entries.map(\.entryPath)
    }

    @Test func excludesMacOnlyFiles() throws {
        let root = try makeTempDir()
        let top = root + "/top"
        makeDir(top)
        touch(top + "/.DS_Store")
        touch(top + "/._a.txt")
        makeDir(top + "/__MACOSX")
        touch(top + "/__MACOSX/x")
        touch(top + "/.gitignore")
        touch(top + "/a.txt")

        let collection = try ZipCollector.collect([top])

        #expect(paths(collection) == ["top/", "top/.gitignore", "top/a.txt"])
        #expect(collection.excludedCount == 3)
        #expect(collection.fileCount == 2)
    }

    @Test func entryPathsAreNFC() throws {
        let root = try makeTempDir()
        let top = root + "/" + nfd("사진")
        makeDir(top)
        touch(top + "/" + nfd("여름.jpg"))

        let collection = try ZipCollector.collect([top])

        #expect(collection.entries.allSatisfy { UnicodeNormalization.isNFC($0.entryPath) })
        #expect(collection.entries.map { Array($0.entryPath.utf8) }
            == [Array("사진/".utf8), Array("사진/여름.jpg".utf8)])
    }

    @Test func skipsSymlinks() throws {
        let root = try makeTempDir()
        let top = root + "/top"
        makeDir(top)
        touch(top + "/real.txt")
        #expect(symlink(top + "/real.txt", top + "/link.txt") == 0)

        let collection = try ZipCollector.collect([top])

        #expect(paths(collection) == ["top/", "top/real.txt"])
        #expect(collection.skippedLinkCount == 1)
    }

    @Test func keepsEmptyFolder() throws {
        let root = try makeTempDir()
        let top = root + "/top"
        makeDir(top)
        makeDir(top + "/빈")

        let collection = try ZipCollector.collect([top])

        #expect(collection.entries.last == ZipEntry(
            sourcePath: top + "/빈", entryPath: "top/빈/", kind: .directory
        ))
    }

    @Test func renamesDuplicateTopLevelNames() throws {
        let root = try makeTempDir()
        makeDir(root + "/one")
        makeDir(root + "/two")
        makeDir(root + "/one/dir")
        makeDir(root + "/two/dir")
        touch(root + "/one/a.txt")
        touch(root + "/two/" + nfd("a.txt"))

        let collection = try ZipCollector.collect([
            root + "/one/a.txt", root + "/two/a.txt", root + "/one/dir", root + "/two/dir",
        ])

        #expect(paths(collection) == ["a.txt", "a 2.txt", "dir/", "dir 2/"])
    }

    @Test func onlyExcludedIsNothingToArchive() throws {
        let root = try makeTempDir()
        touch(root + "/.DS_Store")

        #expect(throws: ZipError.nothingToArchive) {
            try ZipCollector.collect([root + "/.DS_Store"])
        }
    }

    @Test func unreadableFolderThrows() throws {
        let root = try makeTempDir()
        let locked = root + "/locked"
        makeDir(locked)
        chmod(locked, 0o000)
        defer { chmod(locked, 0o755) }

        #expect(throws: ZipError.unreadable(path: locked)) {
            try ZipCollector.collect([locked])
        }
    }

    // 리뷰 M1: 앱이 압축 중 종료되어 남은 임시 파일이 다음 zip에 들어가지 않는다
    @Test func excludesLeftoverTempFiles() throws {
        let root = try makeTempDir()
        let top = root + "/top"
        makeDir(top)
        touch(top + "/.shims-zip-1234.tmp")
        touch(top + "/a.txt")

        let collection = try ZipCollector.collect([top])

        #expect(paths(collection) == ["top/", "top/a.txt"])
        #expect(collection.excludedCount == 1)
    }
}
