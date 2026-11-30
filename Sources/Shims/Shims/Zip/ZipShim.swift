import SwiftUI

/// 압축 한 번의 결과.
enum ZipOutcome: Equatable, Sendable {
    case success(ZipResult)
    case failure(zipName: String, error: ZipError)

    var notificationText: String {
        switch self {
        case .success(let result):
            var parts = [
                "\((result.zipPath as NSString).lastPathComponent) 만듦",
                "\(result.fileCount)개 파일",
            ]
            if result.excludedCount > 0 { parts.append(".DS_Store 등 \(result.excludedCount)개 제외") }
            if result.skippedLinkCount > 0 { parts.append("링크 \(result.skippedLinkCount)개 제외") }
            return parts.joined(separator: " · ")
        case .failure(_, .nothingToArchive):
            return "담을 파일이 없음"
        case .failure(let zipName, .unreadable(let path)):
            return "\(zipName)을 만들지 못함: \((path as NSString).lastPathComponent)을 읽을 수 없음"
        case .failure(let zipName, .writeFailed(let message)):
            return "\(zipName)을 만들지 못함: \(message)"
        }
    }
}

/// 한글 파일명이 윈도우에서 깨지지 않고 맥 전용 파일이 빠진 zip을 만드는 shim.
/// 입력 경로: Finder 우클릭 메뉴(ShimsFinderSync 확장). docs/specs/zip.md
@MainActor
@Observable
final class ZipShim: Shim {
    let id = "zip"
    let name = "윈도우용 압축"
    let systemImage = "doc.zipper"
    let summary = "한글 파일명이 윈도우에서 깨지지 않고 .DS_Store 등이 빠진 zip을 만듭니다."
    let usesFinderExtension = true

    enum Action {
        static let compress = "compress"
    }

    /// 압축 중인 zip의 표시 이름 (번호를 붙이기 전 이름)
    private(set) var inProgress: [String] = []
    /// 최근 결과. 최근 것이 앞에 온다.
    private(set) var recent: [ZipOutcome] = []

    func makeMenuView() -> AnyView {
        AnyView(ZipMenuView(shim: self))
    }

    func makeSettingsView() -> AnyView {
        AnyView(ZipSettingsView(shim: self))
    }

    func handle(_ request: ShimURL.Request) -> Bool {
        guard request.action == Action.compress, !request.paths.isEmpty else { return false }
        compress(request.paths)
        return true
    }

    func compress(_ paths: [String]) {
        let zipName = ZipArchiver.baseName(for: paths)
        inProgress.append(zipName)
        Task {
            let outcome = await Task.detached(priority: .userInitiated) { () -> ZipOutcome in
                do throws(ZipError) {
                    return .success(try ZipArchiver.archive(paths))
                } catch {
                    return .failure(zipName: zipName, error: error)
                }
            }.value
            if let index = inProgress.firstIndex(of: zipName) {
                inProgress.remove(at: index)
            }
            recent = Array(([outcome] + recent).prefix(3))
            Notifier.post(title: name, body: outcome.notificationText)
        }
    }
}
