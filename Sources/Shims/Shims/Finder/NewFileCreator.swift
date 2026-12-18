import Foundation

/// 새 텍스트 파일을 만들지 못한 이유.
enum NewFileError: Error, Equatable, Sendable {
    case permissionDenied
    case folderMissing
    case other(String)

    var message: String {
        switch self {
        case .permissionDenied: "이 폴더에 쓸 권한이 없음"
        case .folderMissing: "폴더를 찾을 수 없음"
        case .other(let message): message
        }
    }
}

/// 폴더에 빈 `새 텍스트 파일.txt`를 만든다. 이미 있으면 ` 2`, ` 3`…을 붙인다.
///
/// 이름을 NFC로 남기려고 POSIX `open`을 쓴다 (`FileManager`에 넘기면 NFD로 분해된다).
/// `O_EXCL`이라 이미 있는 이름이면 실패하므로 덮어쓰지 않는다. APFS는 정규화를 구분하지 않아서
/// NFD 이름의 같은 파일도 이미 있는 것으로 본다. docs/specs/finder-extras.md
enum NewFileCreator {
    static let baseName = "새 텍스트 파일"
    static let pathExtension = "txt"
    private static let maxAttempts = 10_000

    static func candidateName(number: Int) -> String {
        number == 1 ? "\(baseName).\(pathExtension)" : "\(baseName) \(number).\(pathExtension)"
    }

    /// 만든 파일의 전체 경로를 돌려준다.
    static func create(in folder: String) throws(NewFileError) -> String {
        for number in 1...maxAttempts {
            let path = (folder + "/" + candidateName(number: number)).precomposedStringWithCanonicalMapping
            let fd = path.withCString { open($0, O_CREAT | O_EXCL | O_WRONLY, 0o644) }
            if fd >= 0 {
                close(fd)
                return path
            }
            switch errno {
            case EEXIST: continue
            case ENOENT, ENOTDIR: throw .folderMissing
            case EACCES, EPERM, EROFS: throw .permissionDenied
            case let code: throw .other(ZipArchiver.message(forPOSIX: code))
            }
        }
        throw .other("이름을 정할 수 없음")
    }
}
