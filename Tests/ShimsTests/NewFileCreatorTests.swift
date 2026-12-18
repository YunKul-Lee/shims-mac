import Foundation
import Testing
@testable import Shims

/// readdir로 읽은 디스크 이름 (정규화하지 않은 바이트 그대로).
private func diskNames(_ dir: String) -> [String] {
    guard let handle = opendir(dir) else { return [] }
    defer { closedir(handle) }
    var names: [String] = []
    while let entry = readdir(handle) {
        let name = withUnsafeBytes(of: entry.pointee.d_name) { raw in
            String(decoding: raw.prefix(Int(entry.pointee.d_namlen)), as: UTF8.self)
        }
        if name != "." && name != ".." { names.append(name) }
    }
    return names
}

struct NewFileCreatorTests {
    @Test func names() {
        #expect(NewFileCreator.candidateName(number: 1) == "새 텍스트 파일.txt")
        #expect(NewFileCreator.candidateName(number: 2) == "새 텍스트 파일 2.txt")
    }

    @Test func createsNFCEmptyFile_thenNumbers() throws {
        let root = try makeTempDir()
        let first = try NewFileCreator.create(in: root)
        let second = try NewFileCreator.create(in: root)
        #expect(first == root + "/새 텍스트 파일.txt")
        #expect(second == root + "/새 텍스트 파일 2.txt")
        #expect(diskNames(root).count == 2)
        #expect(diskNames(root).allSatisfy(UnicodeNormalization.isNFC))
        #expect(FileManager.default.contents(atPath: first) == Data())
    }

    @Test func nfdExistingNameCountsAsTaken() throws {
        let root = try makeTempDir()
        touch(root + "/" + nfd("새 텍스트 파일.txt"), contents: "keep")
        let created = try NewFileCreator.create(in: root)
        #expect(created.hasSuffix("새 텍스트 파일 2.txt"))
        #expect(readText(root + "/" + nfd("새 텍스트 파일.txt")) == "keep")
    }

    @Test func readOnlyFolderFails() throws {
        let root = try makeTempDir()
        chmod(root, 0o555)
        defer { chmod(root, 0o755) }
        #expect(throws: NewFileError.permissionDenied) { try NewFileCreator.create(in: root) }
        #expect(diskNames(root).isEmpty)
    }

    @Test func missingFolderFails() {
        #expect(throws: NewFileError.folderMissing) { try NewFileCreator.create(in: "/nonexistent-\(UUID())") }
    }

    @Test func messages() {
        #expect(NewFileError.permissionDenied.message == "이 폴더에 쓸 권한이 없음")
        #expect(NewFileError.folderMissing.message == "폴더를 찾을 수 없음")
        #expect(NewFileError.other("x").message == "x")
    }
}
