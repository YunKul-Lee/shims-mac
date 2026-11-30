import Foundation

/// 쓰는 중인 파일을 건드리지 않도록, 크기와 수정 시간이 `quietPeriod` 동안 그대로인 항목만 내보낸다.
struct SettleTracker {
    struct Snapshot: Equatable, Sendable {
        let size: Int64
        let modified: Date
    }

    let quietPeriod: TimeInterval
    /// 경로 → 마지막으로 본 상태와 그 상태가 시작된 시각
    private var pending: [String: (snapshot: Snapshot?, since: Date)] = [:]

    init(quietPeriod: TimeInterval) {
        self.quietPeriod = quietPeriod
    }

    var isEmpty: Bool { pending.isEmpty }

    /// 항목을 지켜보기 시작한다. 이미 지켜보는 중이면 그대로 둔다 (상태 비교가 변화를 잡는다).
    mutating func note(_ path: String, now: Date) {
        if pending[path] == nil {
            pending[path] = (nil, now)
        }
    }

    /// 안정된 항목을 꺼낸다. `stat`이 nil을 돌려준 항목(사라짐)은 버린다.
    /// 깊은 경로가 먼저 오도록 정렬한다 (상위 폴더 이름이 먼저 바뀌면 하위 경로가 무효가 된다).
    mutating func takeSettled(now: Date, stat: (String) -> Snapshot?) -> [String] {
        var settled: [String] = []
        for (path, entry) in pending {
            guard let current = stat(path) else {
                pending[path] = nil
                continue
            }
            if current == entry.snapshot, now.timeIntervalSince(entry.since) >= quietPeriod {
                settled.append(path)
                pending[path] = nil
            } else if current != entry.snapshot {
                pending[path] = (current, now)
            }
        }
        return settled.sorted { depth($0) > depth($1) || (depth($0) == depth($1) && $0 < $1) }
    }

    private func depth(_ path: String) -> Int {
        path.utf8.reduce(0) { $1 == UInt8(ascii: "/") ? $0 + 1 : $0 }
    }
}
