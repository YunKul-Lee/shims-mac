import Foundation
import Testing
@testable import Shims

@MainActor
struct ZipShimTests {
    @Test func notificationTexts() {
        let result = ZipResult(zipPath: "/x/보고서.zip", fileCount: 12, excludedCount: 3, skippedLinkCount: 0)
        #expect(ZipOutcome.success(result).notificationText == "보고서.zip 만듦 · 12개 파일 · .DS_Store 등 3개 제외")

        let withLinks = ZipResult(zipPath: "/x/a.zip", fileCount: 1, excludedCount: 0, skippedLinkCount: 2)
        #expect(ZipOutcome.success(withLinks).notificationText == "a.zip 만듦 · 1개 파일 · 링크 2개 제외")

        #expect(ZipOutcome.failure(zipName: "보고서.zip", error: .unreadable(path: "/x/a.txt")).notificationText
            == "보고서.zip을 만들지 못함: a.txt을 읽을 수 없음")
        #expect(ZipOutcome.failure(zipName: "a.zip", error: .writeFailed(message: "디스크 꽉 참")).notificationText
            == "a.zip을 만들지 못함: 디스크 꽉 참")
        #expect(ZipOutcome.failure(zipName: "a.zip", error: .nothingToArchive).notificationText == "담을 파일이 없음")
    }

    @Test func handlesCompressRequest() async throws {
        let root = try makeTempDir()
        touch(root + "/a.txt", contents: "a")
        let shim = ZipShim()

        let handled = shim.handle(ShimURL.Request(shimID: "zip", action: "compress", paths: [root + "/a.txt"]))

        #expect(handled)
        for _ in 0..<100 where shim.recent.isEmpty {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(shim.recent.first == .success(ZipResult(
            zipPath: root + "/a.txt.zip", fileCount: 1, excludedCount: 0, skippedLinkCount: 0
        )))
        #expect(shim.inProgress.isEmpty)
    }

    @Test func ignoresUnknownAction() {
        #expect(!ZipShim().handle(ShimURL.Request(shimID: "zip", action: "x", paths: ["/tmp"])))
    }
}
