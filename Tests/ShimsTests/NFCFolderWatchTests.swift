import Foundation
import Testing
@testable import Shims

struct SettleTrackerTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 0)
    private func snap(_ size: Int64) -> SettleTracker.Snapshot {
        .init(size: size, modified: Date(timeIntervalSinceReferenceDate: 0))
    }

    @Test func settlesAfterQuietPeriod() {
        var tracker = SettleTracker(quietPeriod: 2)
        tracker.note("/a", now: t0)
        #expect(tracker.takeSettled(now: t0, stat: { _ in snap(1) }).isEmpty) // 처음 본 상태
        #expect(tracker.takeSettled(now: t0 + 1, stat: { _ in snap(1) }).isEmpty)
        #expect(tracker.takeSettled(now: t0 + 2, stat: { _ in snap(1) }) == ["/a"])
        #expect(tracker.isEmpty)
    }

    @Test func growingFileWaits() {
        var tracker = SettleTracker(quietPeriod: 2)
        tracker.note("/a", now: t0)
        _ = tracker.takeSettled(now: t0, stat: { _ in snap(1) })
        #expect(tracker.takeSettled(now: t0 + 2, stat: { _ in snap(5) }).isEmpty) // 커지는 중
        #expect(tracker.takeSettled(now: t0 + 3, stat: { _ in snap(5) }).isEmpty)
        #expect(tracker.takeSettled(now: t0 + 4, stat: { _ in snap(5) }) == ["/a"])
    }

    @Test func dropsMissingItems() {
        var tracker = SettleTracker(quietPeriod: 2)
        tracker.note("/a", now: t0)
        #expect(tracker.takeSettled(now: t0, stat: { _ in nil }).isEmpty)
        #expect(tracker.isEmpty)
    }

    @Test func deeperPathsComeFirst() {
        var tracker = SettleTracker(quietPeriod: 0)
        for path in ["/d", "/d/e/f", "/d/e"] { tracker.note(path, now: t0) }
        _ = tracker.takeSettled(now: t0, stat: { _ in snap(1) })
        #expect(tracker.takeSettled(now: t0, stat: { _ in snap(1) }) == ["/d/e/f", "/d/e", "/d"])
    }
}

@MainActor
struct NFCFolderWatchTests {
    private let dir: String
    private let nfd = "감시파일.txt".decomposedStringWithCanonicalMapping

    init() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("NFCFolderWatchTests-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    }

    @Test func excludesHiddenAndPartialDownloads() {
        #expect(NFCFolderWatch.isExcluded(name: ".DS_Store"))
        #expect(NFCFolderWatch.isExcluded(name: "파일.zip.crdownload"))
        #expect(NFCFolderWatch.isExcluded(name: "파일.PART"))
        #expect(!NFCFolderWatch.isExcluded(name: "파일.zip"))
    }

    /// POSIX로 만들어 이름의 정규화 형태를 그대로 둔다.
    private func touch(_ path: String) {
        let fd = path.withCString { open($0, O_CREAT | O_WRONLY, 0o644) }
        precondition(fd >= 0, "open failed: \(path)")
        close(fd)
    }

    private func storedNames(_ path: String) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
    }

    private func allNFC(_ path: String) -> Bool {
        storedNames(path).allSatisfy(UnicodeNormalization.isNFC)
    }

    /// 조건이 참이 될 때까지 최대 10초 기다린다.
    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<100 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    private func makeWatch() -> NFCFolderWatch {
        NFCFolderWatch(quietPeriod: 0.3, tickInterval: 0.1) { _ in }
    }

    @Test func convertsExistingItemsWhenAdded() async {
        touch(dir + "/" + nfd)
        let watch = makeWatch()
        watch.setFolders([dir])
        defer { watch.stop() }
        #expect(await eventually { allNFC(dir) && storedNames(dir).count == 1 })
    }

    @Test func convertsNewFiles() async throws {
        let watch = makeWatch()
        watch.setFolders([dir])
        defer { watch.stop() }
        try await Task.sleep(for: .milliseconds(300)) // 스트림이 시작되길 기다린다
        touch(dir + "/" + nfd)
        #expect(await eventually { allNFC(dir) && storedNames(dir).count == 1 })
    }

    @Test func convertsFolderMovedInWithChildren() async throws {
        // 감시 밖에서 NFD 폴더와 파일을 만든 뒤 옮겨 넣는다 (Finder로 끌어 넣기와 같다).
        let outside = dir + "-outside"
        let folderName = "폴더".decomposedStringWithCanonicalMapping
        try FileManager.default.createDirectory(atPath: outside + "/" + folderName,
                                                withIntermediateDirectories: true)
        touch(outside + "/" + folderName + "/" + nfd)

        let watch = makeWatch()
        watch.setFolders([dir])
        defer { watch.stop() }
        try await Task.sleep(for: .milliseconds(300))
        #expect(rename(outside + "/" + folderName, dir + "/" + folderName) == 0)

        let converted = await eventually {
            guard let folder = storedNames(dir).first, UnicodeNormalization.isNFC(folder) else {
                return false
            }
            return allNFC(dir + "/" + folder) && storedNames(dir + "/" + folder).count == 1
        }
        #expect(converted)
    }

    @Test func leavesPartialDownloadsAlone() async throws {
        let watch = makeWatch()
        watch.setFolders([dir])
        defer { watch.stop() }
        try await Task.sleep(for: .milliseconds(300))
        let partial = nfd + ".crdownload"
        touch(dir + "/" + partial)
        touch(dir + "/" + nfd) // 같이 넣은 일반 파일이 바뀌면 한 차례 처리가 끝난 것이다
        #expect(await eventually { storedNames(dir).contains { $0.hasSuffix(".txt") && UnicodeNormalization.isNFC($0) } })
        let stillPartial = storedNames(dir).first { $0.hasSuffix(".crdownload") }
        #expect(stillPartial.map { !UnicodeNormalization.isNFC($0) } == true)
    }
}
