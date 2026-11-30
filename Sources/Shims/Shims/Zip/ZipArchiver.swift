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
        let tempPath = directory + "/.shims-zip-\(UUID().uuidString).tmp"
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
            throw .writeFailed(message: error.localizedDescription)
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
                    throw .writeFailed(message: error.localizedDescription)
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
                    try handle.seek(toOffset: UInt64(position))
                    return try handle.read(upToCount: chunk) ?? Data()
                } catch {
                    readFailed = true
                    throw error
                }
            }
        } catch {
            if readFailed { throw .unreadable(path: entry.sourcePath) }
            throw .writeFailed(message: error.localizedDescription)
        }
    }

    /// 겹치지 않는 첫 번호의 이름으로 임시 파일을 옮기고 최종 경로를 돌려준다.
    private static func moveIntoPlace(_ tempPath: String, directory: String, base: String) throws(ZipError) -> String {
        var number = 1
        while true {
            let target = directory + "/" + candidateName(base: base, number: number)
            let status = tempPath.withCString { from in
                target.withCString { to in renamex_np(from, to, UInt32(RENAME_EXCL)) }
            }
            if status == 0 { return target }
            guard errno == EEXIST else {
                throw .writeFailed(message: String(cString: strerror(errno)))
            }
            number += 1
        }
    }
}
