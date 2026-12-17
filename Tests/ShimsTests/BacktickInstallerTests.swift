import Foundation
import Testing
@testable import Shims

func readText(_ path: String) -> String? {
    FileManager.default.contents(atPath: path).flatMap { String(data: $0, encoding: .utf8) }
}

func writeText(_ path: String, _ text: String) {
    precondition(FileManager.default.createFile(atPath: path, contents: Data(text.utf8)))
}

func isSymlink(_ path: String) -> Bool {
    var info = stat()
    return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFLNK
}

/// 임시 홈을 쓰는 설치기. `dir`(KeyBindings)는 만들지 않은 상태로 시작한다.
struct InstallerFixture {
    let root: String
    let dir: String
    let dotfiles: String
    let installer: BacktickInstaller
    var backup: String { dir + "/DefaultKeyBinding.dict.shims-backup" }

    init() throws {
        root = try makeTempDir()
        dir = root + "/KeyBindings"
        dotfiles = root + "/dotfiles"
        makeDir(dotfiles)
        installer = BacktickInstaller(directory: dir, defaults: UserDefaults(suiteName: "ShimsTests-\(UUID().uuidString)")!)
    }
}

struct BacktickInstallerTests {
    let original = "/* mine */\n{\n    \"^w\" = \"deleteWordBackward:\";\n}\n"

    @Test func createsFileAndFolder_thenDeletesFile() throws {
        let f = try InstallerFixture()
        try f.installer.install()
        #expect(f.installer.filePath == f.dir + "/DefaultKeyBinding.dict")
        #expect(readText(f.installer.filePath) == KeyBindingEdit.newFileContents)
        #expect(!FileManager.default.fileExists(atPath: f.backup))
        try f.installer.uninstall()
        #expect(!FileManager.default.fileExists(atPath: f.installer.filePath))
        #expect(FileManager.default.fileExists(atPath: f.dir))
    }

    @Test func mergesExistingFile_backupOnce_restoresBytes() throws {
        let f = try InstallerFixture()
        makeDir(f.dir)
        writeText(f.installer.filePath, original)
        try f.installer.install()
        #expect(readText(f.installer.filePath) == (try KeyBindingEdit.inserting(into: original)))
        #expect(readText(f.backup) == original)
        try f.installer.uninstall()
        #expect(readText(f.installer.filePath) == original)

        writeText(f.installer.filePath, original + "// edited\n")
        try f.installer.install()
        #expect(readText(f.backup) == original)
    }

    @Test func installTwiceUninstallTwiceIsSafe() throws {
        let f = try InstallerFixture()
        try f.installer.install()
        try f.installer.install()
        #expect(readText(f.installer.filePath) == KeyBindingEdit.newFileContents)
        try f.installer.uninstall()
        try f.installer.uninstall()
        #expect(!FileManager.default.fileExists(atPath: f.installer.filePath))
    }

    @Test func refusalLeavesFileUntouched() throws {
        let f = try InstallerFixture()
        makeDir(f.dir)
        let conflicting = "{ \"₩\" = \"noop:\"; }"
        writeText(f.installer.filePath, conflicting)
        #expect(throws: BacktickError.conflict) { try f.installer.install() }
        #expect(readText(f.installer.filePath) == conflicting)
        #expect(!FileManager.default.fileExists(atPath: f.backup))
    }

    @Test func fileSymlinkIsKept() throws {
        let f = try InstallerFixture()
        makeDir(f.dir)
        writeText(f.dotfiles + "/kb.dict", original)
        try FileManager.default.createSymbolicLink(atPath: f.installer.filePath, withDestinationPath: f.dotfiles + "/kb.dict")
        try f.installer.install()
        #expect(isSymlink(f.installer.filePath))
        #expect(readText(f.dotfiles + "/kb.dict")?.contains(KeyBindingEdit.marker) == true)
        #expect(readText(f.dotfiles + "/kb.dict.shims-backup") == original)
        try f.installer.uninstall()
        #expect(isSymlink(f.installer.filePath))
        #expect(readText(f.dotfiles + "/kb.dict") == original)
    }

    @Test func directorySymlinkIsKept() throws {
        let f = try InstallerFixture()
        makeDir(f.dotfiles + "/KeyBindings")
        try FileManager.default.createSymbolicLink(atPath: f.dir, withDestinationPath: f.dotfiles + "/KeyBindings")
        try f.installer.install()
        #expect(isSymlink(f.dir))
        #expect(readText(f.dotfiles + "/KeyBindings/DefaultKeyBinding.dict") == KeyBindingEdit.newFileContents)
    }

    @Test func brokenSymlinkIsRefused() throws {
        let f = try InstallerFixture()
        makeDir(f.dir)
        try FileManager.default.createSymbolicLink(atPath: f.installer.filePath, withDestinationPath: f.dotfiles + "/missing.dict")
        #expect(throws: BacktickError.brokenLink) { try f.installer.install() }
        #expect(isSymlink(f.installer.filePath))
    }

    @Test func nonUTF8IsRefused() throws {
        let f = try InstallerFixture()
        makeDir(f.dir)
        let bytes = Data([0x7B, 0xFF, 0xFE, 0x7D])
        FileManager.default.createFile(atPath: f.installer.filePath, contents: bytes)
        #expect(throws: BacktickError.notUTF8) { try f.installer.install() }
        #expect(FileManager.default.contents(atPath: f.installer.filePath) == bytes)
    }

    @Test func readOnlyFileIsRefused() throws {
        let f = try InstallerFixture()
        makeDir(f.dir)
        writeText(f.installer.filePath, original)
        chmod(f.installer.filePath, 0o444)
        defer { chmod(f.installer.filePath, 0o644) }
        #expect(throws: BacktickError.permissionDenied) { try f.installer.install() }
        #expect(readText(f.installer.filePath) == original)
        #expect(!FileManager.default.fileExists(atPath: f.backup))
    }

    @Test func userCreatedFileIsNotDeleted() throws {
        let f = try InstallerFixture()
        makeDir(f.dir)
        writeText(f.installer.filePath, "{\n}\n")
        try f.installer.install()
        try f.installer.uninstall()
        #expect(readText(f.installer.filePath) == "{\n}\n")
    }

    @Test func staleCreatedFlagDoesNotDeleteUserFile() throws {
        let f = try InstallerFixture()
        try f.installer.install()                      // Shims가 만든 파일
        try FileManager.default.removeItem(atPath: f.installer.filePath)
        writeText(f.installer.filePath, "{\n}\n")      // 사용자가 새로 만든 파일
        try f.installer.install()
        try f.installer.uninstall()
        #expect(readText(f.installer.filePath) == "{\n}\n")
    }

    @Test func createdFileMovedToDotfilesIsNotDeleted() throws {
        let f = try InstallerFixture()
        try f.installer.install()                      // Shims가 만든 파일
        try FileManager.default.moveItem(atPath: f.installer.filePath, toPath: f.dotfiles + "/kb.dict")
        try FileManager.default.createSymbolicLink(atPath: f.installer.filePath, withDestinationPath: f.dotfiles + "/kb.dict")
        try f.installer.install()
        try f.installer.uninstall()
        #expect(isSymlink(f.installer.filePath))
        #expect(readText(f.dotfiles + "/kb.dict") == "{\n}\n")
    }

    @Test func createdFileWithUserAdditionsIsKept() throws {
        let f = try InstallerFixture()
        try f.installer.install()
        let edited = KeyBindingEdit.newFileContents.replacingOccurrences(of: "}\n", with: "  \"^w\" = \"deleteWordBackward:\";\n}\n")
        writeText(f.installer.filePath, edited)
        try f.installer.uninstall()
        #expect(readText(f.installer.filePath) == "{\n  \"^w\" = \"deleteWordBackward:\";\n}\n")
    }
}
