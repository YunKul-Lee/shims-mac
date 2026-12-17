import Foundation

/// `DefaultKeyBinding.dict`에 백틱 고정 줄을 넣고 뺀다. 텍스트 편집은 `KeyBindingEdit`이 한다.
///
/// - 파일이 심볼릭 링크면 링크를 그대로 두고 가리키는 파일을 고친다 (dotfiles 관리)
/// - 기존 파일을 처음 고칠 때 한 번 백업을 남긴다
/// - Shims가 만든 파일이면 끌 때 남은 바인딩이 없을 경우 지운다
/// docs/specs/backtick.md
struct BacktickInstaller {
    static let fileName = "DefaultKeyBinding.dict"
    static let backupSuffix = ".shims-backup"
    static let createdFileKey = "backtick.createdFile"

    let directory: String
    private let defaults: UserDefaults

    init(directory: String = NSHomeDirectory() + "/Library/KeyBindings", defaults: UserDefaults = .standard) {
        self.directory = directory
        self.defaults = defaults
    }

    var filePath: String { directory + "/" + Self.fileName }

    func install() throws(BacktickError) {
        guard let target = try resolvedTarget() else {
            try createFile()
            return
        }
        let text = try readUTF8(target)
        let result = try KeyBindingEdit.inserting(into: text)
        guard result != text else { return }
        guard access(target, W_OK) == 0 else { throw .permissionDenied }
        // 표시된 줄이 없는 파일은 Shims가 만든 것이 아니다. 예전에 만든 파일을 사용자가 지우고
        // 새로 만들었을 수 있으므로 표시를 지워, 끌 때 사용자 파일을 지우지 않게 한다.
        defaults.removeObject(forKey: Self.createdFileKey)
        let backup = target + Self.backupSuffix
        if !FileManager.default.fileExists(atPath: backup) {
            try write(Data(text.utf8), to: backup, options: .withoutOverwriting)
        }
        try write(Data(result.utf8), to: target, options: .atomic)
    }

    func uninstall() throws(BacktickError) {
        guard let target = try? resolvedTarget(),
              let text = try? readUTF8(target)
        else { return }
        let result = KeyBindingEdit.removing(from: text)
        guard result != text else { return }
        // 링크가 가리키는 파일은 사용자가 dotfiles로 옮긴 것이므로 지우지 않는다.
        if defaults.bool(forKey: Self.createdFileKey), target == filePath, KeyBindingEdit.hasNoBindings(result) {
            do {
                try FileManager.default.removeItem(atPath: target)
            } catch {
                throw Self.map(error)
            }
            defaults.removeObject(forKey: Self.createdFileKey)
            return
        }
        guard access(target, W_OK) == 0 else { throw .permissionDenied }
        try write(Data(result.utf8), to: target, options: .atomic)
    }

    /// 고칠 파일의 실제 경로. 파일이 없으면 nil, 링크가 가리키는 파일이 없으면 `brokenLink`.
    private func resolvedTarget() throws(BacktickError) -> String? {
        var info = stat()
        guard lstat(filePath, &info) == 0 else { return nil }
        guard (info.st_mode & S_IFMT) == S_IFLNK else { return filePath }
        guard let resolved = realpath(filePath, nil) else { throw .brokenLink }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private func createFile() throws(BacktickError) {
        do {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        } catch {
            throw Self.map(error)
        }
        try write(Data(KeyBindingEdit.newFileContents.utf8), to: filePath, options: .withoutOverwriting)
        defaults.set(true, forKey: Self.createdFileKey)
    }

    private func readUTF8(_ path: String) throws(BacktickError) -> String {
        guard let data = FileManager.default.contents(atPath: path) else {
            throw access(path, R_OK) == 0 ? .writeFailed : .permissionDenied
        }
        guard let text = String(data: data, encoding: .utf8) else { throw .notUTF8 }
        return text
    }

    private func write(_ data: Data, to path: String, options: Data.WritingOptions) throws(BacktickError) {
        do {
            try data.write(to: URL(fileURLWithPath: path), options: options)
        } catch {
            throw Self.map(error)
        }
    }

    private static func map(_ error: any Error) -> BacktickError {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
           [NSFileWriteNoPermissionError, NSFileReadNoPermissionError].contains(nsError.code) {
            return .permissionDenied
        }
        let posix = (nsError.userInfo[NSUnderlyingErrorKey] as? NSError) ?? nsError
        if posix.domain == NSPOSIXErrorDomain, [Int(EACCES), Int(EPERM)].contains(posix.code) {
            return .permissionDenied
        }
        return .writeFailed
    }
}
