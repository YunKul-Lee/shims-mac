import Foundation
import Testing
@testable import Shims

struct ShimURLTests {
    @Test func roundTripsAwkwardPaths() throws {
        let paths = [
            "/Users/me/문서/보고서 최종.hwp".decomposedStringWithCanonicalMapping,
            "/tmp/a&b=c+d #1?%20.txt",
            "/Volumes/USB 드라이브/100%.zip",
        ]
        let request = ShimURL.Request(shimID: "nfc", action: "convert", paths: paths)
        let parsed = try #require(ShimURL.Request(request.url))

        #expect(parsed.shimID == "nfc")
        #expect(parsed.action == "convert")
        #expect(parsed.paths.count == paths.count)
        // 정규화 형태까지 바이트 단위로 보존되어야 한다.
        for (got, want) in zip(parsed.paths, paths) {
            #expect(got.utf8.elementsEqual(want.utf8), "\(got) != \(want)")
        }
    }

    @Test func rejectsOtherSchemes() {
        #expect(ShimURL.Request(URL(string: "https://nfc/convert?path=/tmp")!) == nil)
        #expect(ShimURL.Request(URL(string: "shims:///convert")!) == nil)
    }
}
