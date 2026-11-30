import Foundation
import Testing
@testable import Shims

struct ZipArchiverTests {
    /// 폴더에 실제로 저장된 이름 (바이트 그대로).
    private func storedNames(_ dir: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir)
    }

    @Test func namesSingleAndMultiple() {
        #expect(ZipArchiver.baseName(for: ["/x/보고서.pdf"]) == "보고서.pdf.zip")
        #expect(ZipArchiver.baseName(for: ["/x/a", "/x/b"]) == "Archive.zip")
        #expect(ZipArchiver.candidateName(base: "Archive.zip", number: 1) == "Archive.zip")
        #expect(ZipArchiver.candidateName(base: "Archive.zip", number: 2) == "Archive 2.zip")
    }

    @Test func zipNameIsNFCOnDisk() throws {
        let root = try makeTempDir()
        let folder = root + "/" + nfd("보고서")
        makeDir(folder)
        touch(folder + "/a.txt", contents: "a")

        let result = try ZipArchiver.archive([folder])

        let zipName = try #require(try storedNames(root).first { $0.hasSuffix(".zip") })
        #expect(Array(zipName.utf8) == Array("보고서.zip".utf8))
        #expect(Array(result.zipPath.utf8) == Array((root + "/보고서.zip").utf8))
    }

    @Test func doesNotOverwrite() throws {
        let root = try makeTempDir()
        touch(root + "/a.txt", contents: "a")
        touch(root + "/b.txt", contents: "b")
        touch(root + "/Archive.zip", contents: "old")

        let result = try ZipArchiver.archive([root + "/a.txt", root + "/b.txt"])

        #expect(result.zipPath == root + "/Archive 2.zip")
        #expect(try String(contentsOfFile: root + "/Archive.zip", encoding: .utf8) == "old")
    }

    @Test func entriesHaveUTF8FlagAndNFCNames() throws {
        let root = try makeTempDir()
        let folder = root + "/" + nfd("사진")
        makeDir(folder)
        touch(folder + "/" + nfd("여름.jpg"), contents: "x")
        touch(folder + "/.DS_Store")

        let result = try ZipArchiver.archive([folder])

        let entries = try readCentralDirectory(result.zipPath)
        #expect(entries.map(\.nameBytes) == [Array("사진/".utf8), Array("사진/여름.jpg".utf8)])
        #expect(entries.allSatisfy { $0.flags & 0x0800 != 0 })
    }

    @Test func roundTripsWithDitto() throws {
        let root = try makeTempDir()
        let folder = root + "/src"
        makeDir(folder)
        makeDir(folder + "/빈")
        touch(folder + "/한글.txt", contents: String(repeating: "내용 ", count: 1000))
        touch(folder + "/empty.txt")

        let result = try ZipArchiver.archive([folder])
        let out = root + "/out"
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", result.zipPath, out]
        try ditto.run()
        ditto.waitUntilExit()

        #expect(ditto.terminationStatus == 0)
        #expect(FileManager.default.contentsEqual(atPath: folder, andPath: out + "/src"))
    }

    @Test func unreadableFileLeavesNothing() throws {
        let root = try makeTempDir()
        let folder = root + "/src"
        makeDir(folder)
        touch(folder + "/ok.txt", contents: "ok")
        touch(folder + "/locked.txt", contents: "secret")
        chmod(folder + "/locked.txt", 0o000)
        defer { chmod(folder + "/locked.txt", 0o644) }

        #expect(throws: ZipError.unreadable(path: folder + "/locked.txt")) {
            try ZipArchiver.archive([folder])
        }
        #expect(try storedNames(root) == ["src"])
    }

    @Test func resultCounts() throws {
        let root = try makeTempDir()
        let folder = root + "/src"
        makeDir(folder)
        touch(folder + "/a.txt", contents: "a")
        touch(folder + "/b.txt", contents: "b")
        touch(folder + "/.DS_Store")
        #expect(symlink(folder + "/a.txt", folder + "/link") == 0)

        let result = try ZipArchiver.archive([folder])

        #expect(result == ZipResult(
            zipPath: root + "/src.zip", fileCount: 2, excludedCount: 1, skippedLinkCount: 1
        ))
    }
}
