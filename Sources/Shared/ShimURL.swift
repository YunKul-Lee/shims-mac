import Foundation

/// 앱 확장(Finder Sync 등) → 본체 앱 요청 형식.
///
///     shims://<shimID>/<action>?path=<경로>&path=<경로>…
///
/// 샌드박스 안의 확장은 파일 이름을 직접 바꿀 수 없으므로,
/// 이 URL을 열어 샌드박스 밖의 본체 앱에 작업을 넘긴다.
/// 본체와 확장 타깃이 이 파일을 함께 컴파일한다.
enum ShimURL {
    static let scheme = "shims"

    struct Request: Equatable, Sendable {
        let shimID: String
        let action: String
        let paths: [String]

        init(shimID: String, action: String, paths: [String] = []) {
            self.shimID = shimID
            self.action = action
            self.paths = paths
        }

        init?(_ url: URL) {
            guard url.scheme == ShimURL.scheme,
                  let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let host = components.host, !host.isEmpty
            else { return nil }
            shimID = host
            action = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            paths = (components.queryItems ?? [])
                .filter { $0.name == "path" }
                .compactMap(\.value)
        }

        var url: URL {
            var components = URLComponents()
            components.scheme = ShimURL.scheme
            components.host = shimID
            components.path = "/" + action
            components.queryItems = paths.map { URLQueryItem(name: "path", value: $0) }
            // URLComponents는 쿼리 값 안의 "+"를 인코딩하지 않는다. 받는 쪽이 공백으로
            // 해석하지 않도록 직접 인코딩한다.
            components.percentEncodedQuery = components.percentEncodedQuery?
                .replacingOccurrences(of: "+", with: "%2B")
            return components.url!
        }
    }
}
