import Foundation

/// zip에 넣을 항목 하나.
struct ZipEntry: Equatable, Sendable {
    enum Kind: Sendable { case file, directory }
    /// 읽을 디스크 경로
    let sourcePath: String
    /// zip 안 경로. NFC이고, 폴더는 "/"로 끝난다
    let entryPath: String
    let kind: Kind
}

struct ZipCollection: Equatable, Sendable {
    var entries: [ZipEntry] = []
    /// `.DS_Store`, `._*`, `__MACOSX`(폴더는 하나로 셈)
    var excludedCount = 0
    var skippedLinkCount = 0
    var fileCount: Int { entries.filter { $0.kind == .file }.count }
}

enum ZipError: Error, Equatable, Sendable {
    case nothingToArchive
    case unreadable(path: String)
    case writeFailed(message: String)
}

/// 고른 경로에서 zip에 담을 항목을 모은다 (docs/specs/zip.md "zip 내용 규칙").
enum ZipCollector {
    /// 압축 중인 임시 파일 이름 앞부분. 앱이 도중에 꺼져 남은 임시 파일이 다음 zip에 들어가지 않게 뺀다.
    static let tempPrefix = ".shims-zip-"

    static func isExcluded(name: String) -> Bool {
        name == ".DS_Store" || name == "__MACOSX" || name.hasPrefix("._") || name.hasPrefix(tempPrefix)
    }

    static func collect(_ paths: [String]) throws(ZipError) -> ZipCollection {
        var collection = ZipCollection()
        // 모든 이름이 NFC이므로 String 비교로 충분하다.
        var topNames: Set<String> = []
        for path in paths {
            let name = UnicodeNormalization.nfc((path as NSString).lastPathComponent)
            if isExcluded(name: name) {
                collection.excludedCount += 1
                continue
            }
            let isDirectory = try kind(of: path) == .directory
            let unique = uniqueName(name, isDirectory: isDirectory, taken: topNames)
            topNames.insert(unique)
            try walk(path, entryPath: unique, into: &collection)
        }
        guard !collection.entries.isEmpty else { throw .nothingToArchive }
        return collection
    }

    private enum Kind { case file, directory, link, other }

    private static func kind(of path: String) throws(ZipError) -> Kind {
        var info = stat()
        guard path.withCString({ lstat($0, &info) }) == 0 else { throw .unreadable(path: path) }
        switch info.st_mode & S_IFMT {
        case S_IFREG: return .file
        case S_IFDIR: return .directory
        case S_IFLNK: return .link
        default: return .other
        }
    }

    private static func walk(_ path: String, entryPath: String, into collection: inout ZipCollection) throws(ZipError) {
        switch try kind(of: path) {
        case .file:
            collection.entries.append(ZipEntry(sourcePath: path, entryPath: entryPath, kind: .file))
        case .link:
            // 윈도우에서는 쓸 수 없고, 따라가면 순환할 수 있다.
            collection.skippedLinkCount += 1
        case .other:
            break
        case .directory:
            collection.entries.append(ZipEntry(sourcePath: path, entryPath: entryPath + "/", kind: .directory))
            let named = try listDirectory(path)
                .map { (stored: $0, nfc: UnicodeNormalization.nfc($0)) }
                .sorted { $0.nfc.utf8.lexicographicallyPrecedes($1.nfc.utf8) }
            for child in named {
                if isExcluded(name: child.nfc) {
                    collection.excludedCount += 1
                    continue
                }
                try walk(path + "/" + child.stored, entryPath: entryPath + "/" + child.nfc, into: &collection)
            }
        }
    }

    /// 폴더의 항목 이름을 디스크에 저장된 바이트 그대로 돌려준다.
    /// `FileManager.contentsOfDirectory`는 `._*` 파일을 목록에서 숨겨서 쓰지 않는다 (직접 확인함).
    private static func listDirectory(_ path: String) throws(ZipError) -> [String] {
        guard let dir = path.withCString({ opendir($0) }) else { throw .unreadable(path: path) }
        defer { closedir(dir) }
        var names: [String] = []
        while let entry = readdir(dir) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { raw in
                String(decoding: raw.prefix(Int(entry.pointee.d_namlen)), as: UTF8.self)
            }
            if name != "." && name != ".." { names.append(name) }
        }
        return names
    }

    /// 맨 위 이름이 겹치면 파일은 확장자 앞에, 폴더는 뒤에 " 2", " 3"…을 붙인다.
    private static func uniqueName(_ name: String, isDirectory: Bool, taken: Set<String>) -> String {
        guard taken.contains(name) else { return name }
        let ext = isDirectory ? "" : (name as NSString).pathExtension
        let stem = ext.isEmpty ? name : (name as NSString).deletingPathExtension
        var number = 2
        while true {
            let candidate = ext.isEmpty ? "\(stem) \(number)" : "\(stem) \(number).\(ext)"
            if !taken.contains(candidate) { return candidate }
            number += 1
        }
    }
}
