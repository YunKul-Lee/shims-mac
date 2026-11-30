import CoreServices
import Foundation

/// FSEvents로 폴더(하위 포함) 안 항목의 변화를 받는다.
///
/// 소유자가 살아 있는 동안만 쓴다. 콜백이 `self`를 붙잡지 않으므로 해제 전에 `stop()`을 불러야 한다.
@MainActor
final class FolderWatcher {
    struct Event: Sendable {
        let path: String
        let flags: FSEventStreamEventFlags

        func has(_ flag: Int) -> Bool { flags & FSEventStreamEventFlags(flag) != 0 }

        /// 항목이 새로 생겼거나 이름이 바뀌어 들어왔을 수 있다.
        var mayHaveAppeared: Bool {
            has(kFSEventStreamEventFlagItemCreated) || has(kFSEventStreamEventFlagItemRenamed)
        }
    }

    private var stream: FSEventStreamRef?
    private let onEvents: @MainActor ([Event]) -> Void

    init(onEvents: @escaping @MainActor ([Event]) -> Void) {
        self.onEvents = onEvents
    }

    /// 감시 대상을 `paths`로 바꾼다. 빈 배열이면 멈춘다.
    func watch(_ paths: [String]) {
        stop()
        guard !paths.isEmpty else { return }

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, count, eventPaths, eventFlags, _ in
            guard let info else { return }
            let watcher = Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue()
            let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as? [String] ?? []
            let events = paths.indices.prefix(count).map { Event(path: paths[$0], flags: eventFlags[$0]) }
            // 디스패치 큐를 .main으로 정했으므로 메인 스레드에서 불린다.
            MainActor.assumeIsolated { watcher.onEvents(events) }
        }
        let flags = kFSEventStreamCreateFlagFileEvents
            | kFSEventStreamCreateFlagUseCFTypes
            | kFSEventStreamCreateFlagNoDefer
        guard let stream = FSEventStreamCreate(
            nil, callback, &context, paths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.3,
            FSEventStreamCreateFlags(flags)
        ) else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }
}
