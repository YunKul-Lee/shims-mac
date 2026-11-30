import Foundation

/// 여러 shim(NFC, Zip 등)과 앱 확장이 함께 쓰는 유니코드 정규화 유틸리티.
///
/// 파일 시스템 API 주의 (APFS에서 확인함):
/// - `FileManager.createFile` / `createDirectory` / `moveItem`, `NSString.fileSystemRepresentation`은
///   NFC 이름을 NFD로 분해해서 디스크에 쓴다.
/// - NFC 이름을 그대로 쓰려면 Swift `String`의 `withCString`으로 POSIX 함수(`open`, `mkdir`, `rename`)를 호출한다.
/// - `FileManager.contentsOfDirectory`는 디스크에 저장된 바이트를 그대로 돌려준다.
enum UnicodeNormalization {
    static func nfc(_ string: String) -> String {
        string.precomposedStringWithCanonicalMapping
    }

    /// 문자열이 이미 NFC인지 바이트 단위로 확인한다.
    ///
    /// 주의: Swift의 `String ==`는 정규화 동등성으로 비교하므로
    /// NFD와 NFC를 같다고 판단한다. 반드시 UTF-8 바이트로 비교해야 한다.
    static func isNFC(_ string: String) -> Bool {
        string.utf8.elementsEqual(nfc(string).utf8)
    }
}
