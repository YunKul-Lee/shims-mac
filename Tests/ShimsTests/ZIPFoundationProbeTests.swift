import Foundation
import Testing
import ZIPFoundation

/// Zip Shim이 기대는 ZIPFoundation 동작을 확인한다 (docs/specs/zip.md "만드는 방법").
struct ZIPFoundationProbeTests {
    @Test func keepsNFCBytesAndSetsUTF8Flag() throws {
        let dir = try makeTempDir()
        let zipPath = dir + "/probe.zip"
        let archive = try Archive(url: URL(fileURLWithPath: zipPath), accessMode: .create)
        let body = Data("내용".utf8)
        for name in ["폴더/한글.txt", "ascii.txt"] {
            try archive.addEntry(
                with: name, type: .file, uncompressedSize: Int64(body.count),
                compressionMethod: .deflate
            ) { position, size in
                body.subdata(in: Int(position)..<Int(position) + size)
            }
        }

        let entries = try readCentralDirectory(zipPath)
        let korean = try #require(entries.first { $0.name.hasSuffix("한글.txt") })
        #expect(korean.nameBytes == Array("폴더/한글.txt".utf8))
        #expect(korean.flags & 0x0800 != 0)
        let ascii = try #require(entries.first { $0.name == "ascii.txt" })
        // 기록용: ASCII 이름에도 플래그가 붙는지
        print("ascii flags:", String(ascii.flags, radix: 16))
    }
}
