import Foundation

struct NFCRenameResult: Sendable, Equatable {
    enum Outcome: Sendable, Equatable {
        /// NFD → NFC로 이름을 바꿨다.
        case renamed
        /// 이미 NFC였다.
        case alreadyNFC
        /// 이름은 바꿨지만 파일 시스템이 다시 NFD로 저장했다 (HFS+ 등).
        case forcedNFDByFileSystem
        /// 같은 NFC 이름의 다른 항목이 이미 있어서 건너뛰었다.
        case conflict
        case failed(String)
    }

    let path: String
    let outcome: Outcome
}

/// 파일·폴더 이름을 NFC로 바꾼다.
///
/// 경로는 `String`으로 다루고 POSIX `rename(2)`를 직접 호출한다.
/// `NSString.fileSystemRepresentation`이나 `FileManager.moveItem`은
/// 이름을 다시 분해(NFD)하거나 "이미 존재함"으로 실패할 수 있기 때문이다.
struct NFCRenamer: Sendable {
    /// 폴더를 넣었을 때 하위 항목까지 처리할지
    var recursive: Bool = true

    func process(_ urls: [URL]) -> [NFCRenameResult] {
        var results: [NFCRenameResult] = []
        for url in urls where url.isFileURL {
            process(path: url.standardizedFileURL.path, into: &results)
        }
        return results
    }

    private func process(path: String, into results: inout [NFCRenameResult]) {
        let fm = FileManager.default
        let parent = (path as NSString).deletingLastPathComponent
        let droppedName = (path as NSString).lastPathComponent
        // 드롭된 URL의 이름이 디스크에 저장된 바이트와 다를 수 있으므로
        // 부모 폴더 목록에서 실제 이름을 찾는다.
        let name = storedName(matching: droppedName, in: parent) ?? droppedName
        let currentPath = parent + "/" + name

        // 하위 항목을 먼저 처리해야 폴더 이름이 바뀌어도 경로가 유효하다.
        if recursive, isRealDirectory(currentPath),
           let children = try? fm.contentsOfDirectory(atPath: currentPath) {
            for child in children {
                process(path: currentPath + "/" + child, into: &results)
            }
        }

        guard !UnicodeNormalization.isNFC(name) else {
            results.append(.init(path: currentPath, outcome: .alreadyNFC))
            return
        }

        let newName = UnicodeNormalization.nfc(name)
        let newPath = parent + "/" + newName

        // 정규화 구분 볼륨(exFAT 등)에서는 NFC 이름의 다른 파일이 따로 있을 수 있다.
        if let siblings = try? fm.contentsOfDirectory(atPath: parent),
           siblings.contains(where: { $0.utf8.elementsEqual(newName.utf8) }) {
            results.append(.init(path: currentPath, outcome: .conflict))
            return
        }

        let status = currentPath.withCString { from in
            newPath.withCString { to in rename(from, to) }
        }
        guard status == 0 else {
            let message = String(cString: strerror(errno))
            results.append(.init(path: currentPath, outcome: .failed(message)))
            return
        }

        // HFS+는 NFC로 바꿔도 NFD로 다시 저장한다. 실제로 저장된 이름을 확인한다.
        if let stored = storedName(matching: newName, in: parent),
           !UnicodeNormalization.isNFC(stored) {
            results.append(.init(path: newPath, outcome: .forcedNFDByFileSystem))
        } else {
            results.append(.init(path: newPath, outcome: .renamed))
        }
    }

    /// 부모 폴더에서 `name`과 정규화 동등한 항목의 실제 이름을 찾는다.
    /// 바이트가 정확히 같은 항목을 우선한다.
    private func storedName(matching name: String, in directory: String) -> String? {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: directory) else {
            return nil
        }
        if let exact = entries.first(where: { $0.utf8.elementsEqual(name.utf8) }) {
            return exact
        }
        return entries.first(where: { $0 == name }) // Swift ==: 정규화 동등 비교
    }

    /// 심볼릭 링크를 따라가지 않는 디렉터리 판별 (패키지(.app 등)는 폴더로 취급)
    private func isRealDirectory(_ path: String) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path) else {
            return false
        }
        return attrs[.type] as? FileAttributeType == .typeDirectory
    }
}
