import Foundation

/// Finder에서 선택한 항목에 NFC 변환 메뉴를 보여줄지 정한다.
/// 본체와 확장 타깃이 이 파일을 함께 컴파일한다.
enum NFCSelection {
    /// 선택한 항목 중 하나라도 바꿀 이름이 있을 수 있으면 true.
    ///
    /// - 이름은 `URL.lastPathComponent`가 아니라 디스크에서 읽는다. 경로 문자열로 만든 URL은
    ///   NFC 이름도 NFD로 분해해 담기 때문이다 (`appendingPathComponent`, `fileURLWithPath`에서 확인함).
    /// - 폴더는 이름이 NFC여도 true다. 하위 항목이 NFD일 수 있는데,
    ///   샌드박스 안의 확장은 폴더 내용을 읽을 수 없어서 확인하지 못한다.
    /// - 정보를 읽지 못한 항목도 true다. 메뉴를 숨겨서 변환을 막는 것보다 낫다.
    static func mayNeedConversion(_ urls: [URL]) -> Bool {
        urls.contains { url in
            guard let values = try? url.resourceValues(forKeys: [.nameKey, .isDirectoryKey]),
                  let name = values.name
            else { return true }
            return values.isDirectory == true || !UnicodeNormalization.isNFC(name)
        }
    }
}
