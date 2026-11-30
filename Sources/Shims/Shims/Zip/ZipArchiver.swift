import Foundation
import ZIPFoundation

struct ZipResult: Equatable, Sendable {
    let zipPath: String
    let fileCount: Int
    let excludedCount: Int
    let skippedLinkCount: Int
}

/// 윈도우용 zip을 만든다 (docs/specs/zip.md).
///
/// 숨김 임시 파일(ASCII 이름)에 쓰고, 다 쓰면 `renamex_np(RENAME_EXCL)`로 NFC 최종 이름을 붙인다.
/// `FileManager`나 `fopen`에 NFC 이름을 넘기면 NFD로 분해되고,
/// `RENAME_EXCL`이라 존재 확인과 이름 붙이기 사이에 다른 파일을 덮어쓸 틈이 없다.
enum ZipArchiver {
    /// 결과 zip 기본 이름(NFC). 하나면 "<이름>.zip", 여러 개면 "Archive.zip".
    static func baseName(for paths: [String]) -> String {
        guard paths.count == 1, let path = paths.first else { return "Archive.zip" }
        return UnicodeNormalization.nfc((path as NSString).lastPathComponent) + ".zip"
    }

    /// number가 1이면 base 그대로, 아니면 "<base에서 .zip 뺀 것> n.zip".
    static func candidateName(base: String, number: Int) -> String {
        guard number > 1 else { return base }
        return String(base.dropLast(".zip".count)) + " \(number).zip"
    }

    /// 첫 항목의 부모 폴더에 zip을 만든다.
    static func archive(_ paths: [String]) throws(ZipError) -> ZipResult {
        let collection = try ZipCollector.collect(paths)
        let directory = ((paths.first ?? "") as NSString).deletingLastPathComponent
        let tempPath = directory + "/" + ZipCollector.tempPrefix + "\(UUID().uuidString).tmp"
        do {
            try write(collection.entries, to: tempPath)
            let zipPath = try moveIntoPlace(tempPath, directory: directory, base: baseName(for: paths))
            return ZipResult(
                zipPath: zipPath,
                fileCount: collection.fileCount,
                excludedCount: collection.excludedCount,
                skippedLinkCount: collection.skippedLinkCount
            )
        } catch {
            _ = tempPath.withCString { unlink($0) }
            throw error
        }
    }

    private static func write(_ entries: [ZipEntry], to tempPath: String) throws(ZipError) {
        let archive: Archive
        do {
            archive = try Archive(url: URL(fileURLWithPath: tempPath), accessMode: .create)
        } catch {
            throw .writeFailed(message: writeFailureMessage(error))
        }
        for entry in entries {
            let modified = (try? FileManager.default.attributesOfItem(atPath: entry.sourcePath))?[.modificationDate]
                as? Date ?? Date()
            switch entry.kind {
            case .directory:
                do {
                    try archive.addEntry(
                        with: entry.entryPath, type: .directory, uncompressedSize: Int64(0),
                        modificationDate: modified, provider: { _, _ in Data() }
                    )
                } catch {
                    throw .writeFailed(message: writeFailureMessage(error))
                }
            case .file:
                try addFile(entry, modified: modified, to: archive)
            }
        }
    }

    private static func addFile(_ entry: ZipEntry, modified: Date, to archive: Archive) throws(ZipError) {
        guard let handle = FileHandle(forReadingAtPath: entry.sourcePath) else {
            throw .unreadable(path: entry.sourcePath)
        }
        defer { try? handle.close() }
        let size: UInt64
        do {
            size = try handle.seekToEnd()
        } catch {
            throw .unreadable(path: entry.sourcePath)
        }
        var readFailed = false
        do {
            try archive.addEntry(
                with: entry.entryPath, type: .file, uncompressedSize: Int64(size),
                modificationDate: modified, compressionMethod: .deflate
            ) { position, chunk in
                do {
                    return try readChunk(handle, at: position, count: chunk)
                } catch {
                    readFailed = true
                    throw error
                }
            }
        } catch {
            if readFailed { throw .unreadable(path: entry.sourcePath) }
            throw .writeFailed(message: writeFailureMessage(error))
        }
    }

    struct ShortReadError: Error {}

    /// 요청한 만큼 정확히 읽는다. 압축 중에 파일이 줄어들어 덜 읽히면 실패한다.
    /// 그대로 두면 헤더에 적은 크기와 실제 내용이 어긋난 zip이 된다.
    static func readChunk(_ handle: FileHandle, at position: Int64, count: Int) throws -> Data {
        try handle.seek(toOffset: UInt64(position))
        let data = try handle.read(upToCount: count) ?? Data()
        guard data.count == count else { throw ShortReadError() }
        return data
    }

    /// 겹치지 않는 첫 번호의 이름으로 임시 파일을 옮기고 최종 경로를 돌려준다.
    static func moveIntoPlace(
        _ tempPath: String, directory: String, base: String,
        exclusiveRename: (String, String) -> Int32 = renameExclusive
    ) throws(ZipError) -> String {
        var number = 1
        while true {
            let target = directory + "/" + candidateName(base: base, number: number)
            switch exclusiveRename(tempPath, target) {
            case 0:
                return target
            case EEXIST:
                number += 1
            case ENOTSUP, EINVAL:
                // exFAT·FAT는 RENAME_EXCL을 지원하지 않는다 (디스크 이미지로 확인함).
                // O_EXCL로 이름을 먼저 차지한 뒤 그 위로 옮긴다.
                let fd = target.withCString { open($0, O_CREAT | O_EXCL | O_WRONLY, 0o644) }
                if fd < 0 {
                    let code = errno
                    guard code == EEXIST else { throw .writeFailed(message: message(forPOSIX: code)) }
                    number += 1
                    continue
                }
                close(fd)
                let renamed = tempPath.withCString { from in target.withCString { to in rename(from, to) } }
                if renamed == 0 { return target }
                let code = errno
                _ = target.withCString { unlink($0) }
                throw .writeFailed(message: message(forPOSIX: code))
            case let code:
                throw .writeFailed(message: message(forPOSIX: code))
            }
        }
    }

    /// 알림에 보일 쓰기 실패 원인. 라이브러리 오류 이름이나 숨김 임시 파일 경로를 보이지 않는다.
    static func writeFailureMessage(_ error: any Error) -> String {
        var current: NSError? = error as NSError
        while let nsError = current {
            if nsError.domain == NSPOSIXErrorDomain {
                return message(forPOSIX: Int32(nsError.code))
            }
            current = nsError.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return "쓰기 실패 (디스크 공간이나 권한을 확인하세요)"
    }

    static func message(forPOSIX code: Int32) -> String {
        switch code {
        case EACCES, EPERM: return "이 폴더에 쓸 권한이 없음"
        case ENOSPC: return "디스크 공간이 부족함"
        case EROFS: return "읽기 전용 디스크임"
        case ENAMETOOLONG: return "이름이 너무 김"
        default: return String(cString: strerror(code))
        }
    }

    /// `renamex_np(RENAME_EXCL)`. 성공하면 0, 아니면 errno.
    static func renameExclusive(_ from: String, _ to: String) -> Int32 {
        from.withCString { f in
            to.withCString { t in renamex_np(f, t, UInt32(RENAME_EXCL)) == 0 ? 0 : errno }
        }
    }
}
