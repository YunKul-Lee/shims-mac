import Foundation

/// 픽스처는 POSIX로 만든다. `FileManager.createFile`/`createDirectory`는
/// NFC 이름도 NFD로 분해해서 저장하므로 NFC 픽스처를 만들 수 없다.
func touch(_ path: String, contents: String = "") {
    let fd = path.withCString { open($0, O_CREAT | O_WRONLY | O_TRUNC, 0o644) }
    precondition(fd >= 0, "open failed: \(path)")
    if !contents.isEmpty {
        let bytes = Array(contents.utf8)
        precondition(write(fd, bytes, bytes.count) == bytes.count, "write failed: \(path)")
    }
    close(fd)
}

func makeDir(_ path: String) {
    precondition(path.withCString { mkdir($0, 0o755) } == 0, "mkdir failed: \(path)")
}

func makeTempDir() throws -> String {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("ShimsTests-\(UUID().uuidString)").path
    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    return dir
}

func nfd(_ string: String) -> String {
    string.decomposedStringWithCanonicalMapping
}

/// zip 중앙 디렉터리의 항목 하나. 이름은 디코딩하지 않은 바이트 그대로 둔다.
struct CentralEntry {
    let nameBytes: [UInt8]
    let flags: UInt16
    var name: String { String(decoding: nameBytes, as: UTF8.self) }
}

struct ZipParseError: Error {}

/// 라이브러리를 거치지 않고 zip 파일의 중앙 디렉터리를 직접 읽는다.
/// 플래그와 이름 바이트를 확인하는 용도라 ZIP64 EOCD는 다루지 않는다.
func readCentralDirectory(_ zipPath: String) throws -> [CentralEntry] {
    let data = [UInt8](try Data(contentsOf: URL(fileURLWithPath: zipPath)))
    func u16(_ i: Int) -> Int { Int(data[i]) | Int(data[i + 1]) << 8 }
    func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
    guard data.count >= 22,
          let eocd = stride(from: data.count - 22, through: 0, by: -1).first(where: { u32($0) == 0x0605_4b50 })
    else { throw ZipParseError() }
    let count = u16(eocd + 10)
    var offset = u32(eocd + 16)
    var entries: [CentralEntry] = []
    for _ in 0..<count {
        guard u32(offset) == 0x0201_4b50 else { throw ZipParseError() }
        let nameLength = u16(offset + 28)
        let extraLength = u16(offset + 30)
        let commentLength = u16(offset + 32)
        entries.append(CentralEntry(
            nameBytes: Array(data[(offset + 46)..<(offset + 46 + nameLength)]),
            flags: UInt16(u16(offset + 8))
        ))
        offset += 46 + nameLength + extraLength + commentLength
    }
    return entries
}
