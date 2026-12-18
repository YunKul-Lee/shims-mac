import Foundation

/// Finder 확장이 쓰는 경로 도우미. 본체와 확장 타깃이 함께 컴파일한다. docs/specs/finder-extras.md
enum FinderPaths {
    /// "경로 복사"로 클립보드에 넣을 문자열. NFC로 바꾸고 한 줄에 하나씩, 끝 줄바꿈 없이 잇는다.
    static func copyString(_ paths: [String]) -> String {
        paths.map(\.precomposedStringWithCanonicalMapping).joined(separator: "\n")
    }

    /// 패키지(.app 등)가 아닌 폴더인지. 읽지 못하면 false.
    static func isPlainFolder(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]) else { return false }
        return values.isDirectory == true && values.isPackage != true
    }
}
