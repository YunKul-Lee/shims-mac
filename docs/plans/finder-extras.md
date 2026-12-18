# Finder 보강 Shim 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Finder 우클릭에 "새 텍스트 파일", "여기서 터미널 열기", "경로 복사"를 더한다. 빈 곳 우클릭과 항목 우클릭 모두 지원하고, 설정에서 항목별로 켜고 끈다.

**Architecture:** 메뉴에 무엇을 보일지와 경로 복사 문자열은 본체와 확장이 함께 컴파일하는 `Sources/Shared/`의 순수 로직으로 두고 테스트한다. 새 파일·터미널은 확장이 `shims://finder/…`로 본체 `FinderExtrasShim`에 넘기고, 경로 복사는 확장이 바로 클립보드에 넣는다. 항목별 켜짐은 기존 상태 신호에 `finder.<항목>` ID를 더해 확장에 알린다.

**Tech Stack:** Swift 6, SwiftUI, FinderSync, AppKit(`NSWorkspace`, `NSPasteboard`), POSIX `open`, Swift Testing, XcodeGen

**Spec:** [docs/specs/finder-extras.md](../specs/finder-extras.md)

## Global Constraints

- macOS 14.0 이상, Swift 6.0, ad-hoc 서명, 새 의존성 없음
- shim ID `finder`, 이름 "Finder 보강", SF Symbol `contextualmenu.and.cursorarrow`, `usesFinderExtension = true`, `enabledByDefault = true`(기본값)
- 항목 ID와 설정 키(같은 문자열, 기본값 true): `finder.newFile`, `finder.terminal`, `finder.copyPath`
- URL: `shims://finder/newFile?path=<폴더>`, `shims://finder/terminal?path=<폴더>`
- 메뉴 이름·설정 토글 이름: `새 텍스트 파일`, `여기서 터미널 열기`, `경로 복사`. 순서도 이대로, 항목 우클릭에서는 NFC·Zip 뒤
- 새 파일 이름: `새 텍스트 파일.txt`, 그다음 `새 텍스트 파일 2.txt`, `새 텍스트 파일 3.txt`…, NFC, 빈 내용
- 알림 문구: `새 파일을 만들지 못함: <원인>`, `터미널을 열지 못함: <원인>`. 원인: `이 폴더에 쓸 권한이 없음`, `폴더를 찾을 수 없음`, 그 밖은 `ZipArchiver.message(forPOSIX:)`
- 메뉴바 안내: `Finder 우클릭 → 새 텍스트 파일 · 여기서 터미널 열기 · 경로 복사`
- 터미널: 번들 ID `com.apple.Terminal`, `NSWorkspace.open([폴더], withApplicationAt:configuration:)`
- 경로 복사: NFC, `\n`으로 잇고 끝 줄바꿈 없음, 가공 없음
- 파일 이름을 만들 때는 POSIX `open`만 쓴다 (`FileManager`는 NFD로 분해). NFC 확인은 UTF-8 바이트로 (`UnicodeNormalization.isNFC`)
- 테스트 실행: `xcodegen generate && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -scheme Shims test -only-testing:ShimsTests/<Suite>` (테스트 하나만은 이름 뒤에 `()`)

## Review Focus

1. 확장이 이전 버전 본체의 상태(`nfc,zip`만, 항목 ID 없음)를 받음 → `finder` shim ID가 없으니 Finder 보강 메뉴는 숨겨야 한다. 반대로 `finder`는 있는데 항목 ID가 하나도 없으면 세 메뉴 모두 숨긴다 (Task 1 `legacyStateHidesFinderItems`)
2. 상태를 아직 못 받은 확장에서 꺼진 항목(새 파일)을 누름 → 본체가 파일을 만들지 않고 "새 텍스트 파일 메뉴가 꺼져 있습니다. Shims 설정에서 켜세요." 알림 (Task 4 `disabledItemRequestIsRefused`)
3. 같은 폴더에서 새 텍스트 파일을 연달아 누름 → 덮어쓰지 않고 2, 3 번호로 만든다. NFD 이름의 `새 텍스트 파일.txt`가 이미 있어도 같은 이름으로 본다 (Task 3 `nfdExistingNameCountsAsTaken`)
4. 경로가 NFD인 폴더 안의 파일 경로 복사 → 전체 경로가 NFC (Task 1 `copyPathIsNFC`)
5. 대상 폴더가 그사이 지워짐 → 터미널도 새 파일도 실패 알림, 아무것도 만들지 않음 (Task 3 `missingFolderFails`, Task 4 `terminalOnMissingFolderFails`)

---

### Task 1: 메뉴 항목 결정과 경로 복사 문자열 (Shared)

**Files:**
- Modify: `Sources/Shared/ShimStateSignal.swift` (`FinderMenuItem` 확장)
- Create: `Sources/Shared/FinderPaths.swift`
- Modify: `Sources/ShimsFinderSync/FinderSync.swift` (`items` 호출부를 새 시그니처로만 바꿈. 새 메뉴 연결은 Task 5)
- Test: `Tests/ShimsTests/ShimStateSignalTests.swift`, `Tests/ShimsTests/FinderPathsTests.swift`

**Interfaces:**
- Produces:
  - `enum FinderMenuTarget: Equatable { case container; case selection(singlePlainFolder: Bool) }`
  - `FinderMenuItem`에 `case newFile, openTerminal, copyPath` 추가, `var stateID: String` (`nfc`, `zip`, `finder.newFile`, `finder.terminal`, `finder.copyPath`), `static let finderShimID = "finder"`
  - `static func items(target: FinderMenuTarget, enabledIDs: Set<String>?, mayNeedNFC: Bool) -> [FinderMenuItem]` (기존 `items(enabledShimIDs:mayNeedNFC:)`를 대체)
  - `enum FinderPaths { static func copyString(_ paths: [String]) -> String; static func isPlainFolder(_ url: URL) -> Bool }`

- [ ] **Step 1: 실패하는 테스트 작성**

기존 `ShimStateSignalTests`의 메뉴 테스트는 `target: .selection(singlePlainFolder: false)`로 바꿔 그대로 둔다. 추가:

```swift
let all: Set<String> = ["nfc", "zip", "finder", "finder.newFile", "finder.terminal", "finder.copyPath"]

@Test func containerShowsFinderItemsOnly() {
    #expect(FinderMenuItem.items(target: .container, enabledIDs: all, mayNeedNFC: true) == [.newFile, .openTerminal, .copyPath])
}
@Test func singleFolderSelection() {
    #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: true), enabledIDs: all, mayNeedNFC: false)
        == [.compressForWindows, .newFile, .openTerminal, .copyPath])
}
@Test func fileSelectionShowsCopyPathOnly() {
    #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: false), enabledIDs: all, mayNeedNFC: true)
        == [.convertToNFC, .compressForWindows, .copyPath])
}
@Test func perItemToggle() {
    #expect(FinderMenuItem.items(target: .container, enabledIDs: ["finder", "finder.copyPath"], mayNeedNFC: true) == [.copyPath])
}
@Test func legacyStateHidesFinderItems() {
    #expect(FinderMenuItem.items(target: .container, enabledIDs: ["nfc", "zip"], mayNeedNFC: true) == [])
    #expect(FinderMenuItem.items(target: .container, enabledIDs: ["finder"], mayNeedNFC: true) == [])
    // shim이 꺼졌는데 항목 ID만 남은 상태는 본체가 보내지 않지만, 받아도 숨긴다
    #expect(FinderMenuItem.items(target: .container, enabledIDs: ["finder.copyPath"], mayNeedNFC: true) == [])
}
@Test func everythingBeforeStateArrives() {
    #expect(FinderMenuItem.items(target: .container, enabledIDs: nil, mayNeedNFC: true) == [.newFile, .openTerminal, .copyPath])
}
```

`FinderPathsTests`:

```swift
@Test func copyPathJoinsWithNewline() {
    #expect(FinderPaths.copyString(["/a/b c", "/d"]) == "/a/b c\n/d")
    #expect(FinderPaths.copyString(["/a"]) == "/a")
}
@Test func copyPathIsNFC() {
    let result = FinderPaths.copyString([nfd("/Users/x/한글 폴더/보고서.txt")])
    #expect(UnicodeNormalization.isNFC(result))
    #expect(Array(result.utf8) == Array("/Users/x/한글 폴더/보고서.txt".precomposedStringWithCanonicalMapping.utf8))
}
@Test func plainFolderDetection() throws {
    let root = try makeTempDir()
    makeDir(root + "/폴더"); makeDir(root + "/App.app"); touch(root + "/a.txt")
    #expect(FinderPaths.isPlainFolder(URL(fileURLWithPath: root + "/폴더")))
    #expect(!FinderPaths.isPlainFolder(URL(fileURLWithPath: root + "/App.app")))
    #expect(!FinderPaths.isPlainFolder(URL(fileURLWithPath: root + "/a.txt")))
    #expect(!FinderPaths.isPlainFolder(URL(fileURLWithPath: root + "/없음")))
}
```

- [ ] **Step 2: 실패 확인** — `-only-testing:ShimsTests/ShimStateSignalTests -only-testing:ShimsTests/FinderPathsTests`, Expected: 컴파일 실패

- [ ] **Step 3: 구현**

- 순서 `[convertToNFC, compressForWindows, newFile, openTerminal, copyPath]`. `.container`이면 NFC·Zip을 빼고, `.selection(singlePlainFolder: false)`이면 newFile·openTerminal을 뺀다
- 켜짐 판정: NFC·Zip은 지금처럼 `enabledIDs.contains(shimID)`. Finder 항목은 `finderShimID`와 자기 `stateID`가 모두 있어야 한다. `enabledIDs == nil`이면 모두 보인다
- `isPlainFolder`: `resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])`에서 폴더이고 패키지가 아니면 true. 읽지 못하면 false
- `FinderSync.menu(for:)`의 호출을 `items(target: .selection(singlePlainFolder: false), enabledIDs:…)`로만 바꿔 빌드를 유지한다

- [ ] **Step 4: 통과 확인** — Step 2 명령

- [ ] **Step 5: 커밋** — `git commit -m "Finder 보강: 메뉴 항목 결정과 경로 복사 문자열"`

### Task 2: 상태 신호에 항목 ID 더하기

**Files:**
- Modify: `Sources/Shims/Core/Shim.swift`, `Sources/Shims/Core/ShimRegistry.swift` (`broadcastState`)
- Test: `Tests/ShimsTests/ShimRegistryStateIDTests.swift`

**Interfaces:**
- Produces: `Shim.extraStateIDs: [String]` (기본 구현 `[]`). `ShimRegistry.broadcastState()`는 `enabledIDs ∪ (켜진 shim들의 extraStateIDs)`를 보낸다

- [ ] **Step 1: 실패하는 테스트 작성**

가짜 shim(`extraStateIDs`를 바꿀 수 있음)과 `broadcastState:` 클로저로 보낸 집합을 기록한다.

```swift
@Test func broadcastIncludesExtraIDsOfEnabledShims() {
    let finder = FakeShim("finder", extra: ["finder.copyPath"])
    let registry = makeRegistry([FakeShim("nfc"), finder])
    #expect(sent.last == ["nfc", "finder", "finder.copyPath"])
    registry.setEnabled(false, for: finder)
    #expect(sent.last == ["nfc"])
}
@Test func rebroadcastPicksUpChangedExtraIDs() {
    let finder = FakeShim("finder", extra: [])
    let registry = makeRegistry([finder])
    finder.extra = ["finder.newFile"]
    registry.broadcastState()
    #expect(sent.last == ["finder", "finder.newFile"])
}
```

- [ ] **Step 2: 실패 확인** — `-only-testing:ShimsTests/ShimRegistryStateIDTests`, Expected: 컴파일 실패
- [ ] **Step 3: 구현** — 위 Interfaces대로
- [ ] **Step 4: 통과 확인** — Step 2 명령, 그리고 `ShimRegistryDefaultTests`, `ShimRegistryFinderExtensionTests`
- [ ] **Step 5: 커밋** — `git commit -m "상태 신호에 shim별 추가 ID 보내기"`

### Task 3: 새 텍스트 파일 만들기

**Files:**
- Create: `Sources/Shims/Shims/Finder/NewFileCreator.swift`
- Test: `Tests/ShimsTests/NewFileCreatorTests.swift`

**Interfaces:**
- Produces:
  - `enum NewFileError: Error, Equatable, Sendable { case permissionDenied, folderMissing, other(String) }`와 `var message: String` (`이 폴더에 쓸 권한이 없음`, `폴더를 찾을 수 없음`, 연관값 그대로)
  - `enum NewFileCreator { static func candidateName(number: Int) -> String; static func create(in folder: String) throws(NewFileError) -> String }` (만든 파일의 전체 경로)

- [ ] **Step 1: 실패하는 테스트 작성**

```swift
@Test func names() {
    #expect(NewFileCreator.candidateName(number: 1) == "새 텍스트 파일.txt")
    #expect(NewFileCreator.candidateName(number: 2) == "새 텍스트 파일 2.txt")
}
@Test func createsNFCEmptyFile_thenNumbers() throws {
    let root = try makeTempDir()
    let first = try NewFileCreator.create(in: root)
    let second = try NewFileCreator.create(in: root)
    #expect(first == root + "/새 텍스트 파일.txt" && second == root + "/새 텍스트 파일 2.txt")
    // readdir로 읽은 디스크 이름 바이트가 NFC
    #expect(diskNames(root).allSatisfy(UnicodeNormalization.isNFC))
    #expect(FileManager.default.contents(atPath: first) == Data())
}
@Test func nfdExistingNameCountsAsTaken() throws {
    let root = try makeTempDir()
    touch(root + "/" + nfd("새 텍스트 파일.txt"), contents: "keep")
    let created = try NewFileCreator.create(in: root)
    #expect(created.hasSuffix("새 텍스트 파일 2.txt"))
    #expect(readText(root + "/" + nfd("새 텍스트 파일.txt")) == "keep")
}
@Test func readOnlyFolderFails() throws {
    let root = try makeTempDir(); chmod(root, 0o555); defer { chmod(root, 0o755) }
    #expect(throws: NewFileError.permissionDenied) { try NewFileCreator.create(in: root) }
    #expect(diskNames(root).isEmpty)
}
@Test func missingFolderFails() {
    #expect(throws: NewFileError.folderMissing) { try NewFileCreator.create(in: "/nonexistent-\(UUID())") }
}
```

`diskNames(_:)`는 이 테스트 파일에 POSIX `opendir`/`readdir`로 이름 바이트를 읽어 `String`으로 돌려주는 도우미로 둔다.

- [ ] **Step 2: 실패 확인** — `-only-testing:ShimsTests/NewFileCreatorTests`, Expected: 컴파일 실패
- [ ] **Step 3: 구현**

번호 1부터 `open(path, O_CREAT | O_EXCL | O_WRONLY, 0o644)`를 시도한다. 경로는 `folder + "/" + candidateName(number:)`를 NFC로 만든 문자열이다. `EEXIST`면 다음 번호로, 성공하면 닫고 경로를 돌려준다. `ENOENT`/`ENOTDIR`는 `folderMissing`, `EACCES`/`EPERM`/`EROFS`는 `permissionDenied`, 그 밖은 `other(ZipArchiver.message(forPOSIX:))`. 10,000번까지 시도하고 넘으면 `other("이름을 정할 수 없음")`. APFS는 정규화를 구분하지 않으므로 NFD 이름이 있으면 `EEXIST`가 나온다.

- [ ] **Step 4: 통과 확인** — Step 2 명령
- [ ] **Step 5: 커밋** — `git commit -m "Finder 보강: 새 텍스트 파일 만들기"`

### Task 4: FinderExtrasShim, 화면, 등록

**Files:**
- Create: `Sources/Shims/Shims/Finder/FinderExtrasShim.swift`, `Sources/Shims/Shims/Finder/FinderExtrasViews.swift`
- Modify: `Sources/Shims/App/AppDelegate.swift` (`makeShims()`에서 `ZipShim()` 다음에 `FinderExtrasShim()`)
- Modify: `Tests/ShimsTests/AppDelegateShimsTests.swift` (기대 목록 `["nfc", "zip", "finder", "backtick"]`)
- Modify: `README.md` (Shim 목록 표에 한 줄, "Finder 보강" 절)
- Modify: `docs/specs/finder-extras.md` (상태 "구현됨 (실제 앱 확인 전)", 경로에서 "(예정)"·"(작성 예정)" 제거)
- Test: `Tests/ShimsTests/FinderExtrasShimTests.swift`

**Interfaces:**
- Consumes: `NewFileCreator`, `NewFileError` (Task 3), `Shim.extraStateIDs` (Task 2), `FinderMenuItem.stateID` (Task 1)
- Produces: `@MainActor @Observable final class FinderExtrasShim: Shim`
  - `init(defaults: UserDefaults = .standard, reveal: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }, openTerminal: @escaping @MainActor (URL) async throws -> Void = FinderExtrasShim.openInTerminal, notify: @escaping @MainActor (String) -> Void = { Notifier.post(title: "Finder 보강", body: $0) })`
  - `func isItemEnabled(_ item: FinderMenuItem) -> Bool`, `func setItem(_ item: FinderMenuItem, enabled: Bool)` (UserDefaults 키 = `item.stateID`)
  - `var extraStateIDs: [String]`: 켜진 항목의 `stateID`
  - `Action.newFile = "newFile"`, `Action.terminal = "terminal"`

- [ ] **Step 1: 실패하는 테스트 작성**

```swift
@Test func newFileRequestCreatesAndReveals() throws {
    let root = try makeTempDir(); var revealed: [URL] = []
    let shim = FinderExtrasShim(defaults: isolated, reveal: { revealed.append($0) }, openTerminal: { _ in }, notify: { _ in })
    #expect(shim.handle(ShimURL.Request(shimID: "finder", action: "newFile", paths: [root])))
    #expect(revealed == [URL(fileURLWithPath: root + "/새 텍스트 파일.txt")])
}
@Test func newFileFailureNotifies() {
    var notes: [String] = []
    let shim = FinderExtrasShim(defaults: isolated, reveal: { _ in }, openTerminal: { _ in }, notify: { notes.append($0) })
    _ = shim.handle(ShimURL.Request(shimID: "finder", action: "newFile", paths: ["/nonexistent-x"]))
    #expect(notes == ["새 파일을 만들지 못함: 폴더를 찾을 수 없음"])
}
@Test func terminalRequestOpensFolder() async throws { /* openTerminal 기록에 폴더 URL 하나, notes 비어 있음 (짧게 기다림) */ }
@Test func terminalOnMissingFolderFails() async { /* notes == ["터미널을 열지 못함: 폴더를 찾을 수 없음"], openTerminal 호출 없음 */ }
@Test func disabledItemRequestIsRefused() throws {
    let root = try makeTempDir(); var notes: [String] = []
    let shim = FinderExtrasShim(defaults: isolated, reveal: { _ in }, openTerminal: { _ in }, notify: { notes.append($0) })
    shim.setItem(.newFile, enabled: false)
    _ = shim.handle(ShimURL.Request(shimID: "finder", action: "newFile", paths: [root]))
    #expect(notes == ["새 텍스트 파일 메뉴가 꺼져 있습니다. Shims 설정에서 켜세요."])
    #expect(!FileManager.default.fileExists(atPath: root + "/새 텍스트 파일.txt"))
}
@Test func extraStateIDsFollowToggles() {
    let shim = FinderExtrasShim(defaults: isolated, reveal: { _ in }, openTerminal: { _ in }, notify: { _ in })
    #expect(shim.extraStateIDs == ["finder.newFile", "finder.terminal", "finder.copyPath"])
    shim.setItem(.openTerminal, enabled: false)
    #expect(shim.extraStateIDs == ["finder.newFile", "finder.copyPath"])
}
@Test func identity() { /* id "finder", name "Finder 보강", usesFinderExtension, enabledByDefault */ }
@Test func ignoresUnknownActionAndMissingPath() { /* action "x" → false, paths [] → false */ }
```

- [ ] **Step 2: 실패 확인** — `-only-testing:ShimsTests/FinderExtrasShimTests`, Expected: 컴파일 실패
- [ ] **Step 3: 구현**

- `handle`: action과 첫 경로만 쓴다. 항목이 꺼져 있으면 `"<메뉴 이름> 메뉴가 꺼져 있습니다. Shims 설정에서 켜세요."` 알림을 보내고 true
- 새 파일: `NewFileCreator.create` 성공 → `reveal`, 실패 → `notify("새 파일을 만들지 못함: \(error.message)")`
- 터미널: 폴더가 없거나 폴더가 아니면 `notify("터미널을 열지 못함: 폴더를 찾을 수 없음")`. 있으면 `Task { try await openTerminal(url) }`, 오류는 `notify("터미널을 열지 못함: \(error.localizedDescription)")`
- `static func openInTerminal(_ url: URL) async throws`: `NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")`가 nil이면 오류, 있으면 `NSWorkspace.shared.open([url], withApplicationAt:configuration: .init())`
- `setItem` 뒤에는 상태를 다시 보내야 한다. 설정 뷰가 `@Environment(ShimRegistry.self)`의 `broadcastState()`를 토글 변경 때 부른다
- `FinderExtrasSettingsView`: 토글 세 개(Global Constraints 이름), `FinderExtensionRow()`. `FinderExtrasMenuView`: 안내 한 줄(`.caption`, `.secondary`)
- README: 표에 `| **Finder 보강** | 빈 곳·항목 우클릭에 새 텍스트 파일, 여기서 터미널 열기, 경로 복사(NFC)를 더합니다 | Finder 우클릭 |`. 절에는 세 메뉴의 동작, 이름 편집은 Return, 터미널은 기본 터미널만 쓴다는 것을 적는다

- [ ] **Step 4: 통과 확인** — 전체 `xcodebuild -scheme Shims test`, Expected `** TEST SUCCEEDED **`
- [ ] **Step 5: 커밋** — `git commit -m "Finder 보강 shim 추가"`

### Task 5: Finder 확장에 메뉴 연결

확장 타깃에는 단위 테스트가 없다. 판단 로직은 Task 1에서 테스트했고, 여기서는 연결만 한다.

**Files:**
- Modify: `Sources/ShimsFinderSync/FinderSync.swift`

**Interfaces:**
- Consumes: `FinderMenuItem.items(target:enabledIDs:mayNeedNFC:)`, `FinderMenuTarget`, `FinderPaths` (Task 1), URL 형식 (Global Constraints)

- [ ] **Step 1: 구현**

- `menu(for:)`
  - `.contextualMenuForContainer`: `targetedURL()`이 nil이면 nil. 아니면 `target: .container`
  - `.contextualMenuForItems`: 선택이 하나이고 `FinderPaths.isPlainFolder`면 `.selection(singlePlainFolder: true)`, 아니면 false
  - 나머지 메뉴 종류는 nil. 번들 위치 확인(`isBundleInPlace`)은 두 종류 모두에 그대로 둔다
- 메뉴 이름과 SF Symbol: 새 텍스트 파일 `doc.badge.plus`, 여기서 터미널 열기 `terminal`, 경로 복사 `doc.on.clipboard`
- 대상 폴더: 항목 우클릭이면 선택한 폴더, 빈 곳이면 `targetedURL()`
- 새 파일·터미널: `send(ShimURL.Request(shimID: "finder", action: "newFile"/"terminal", paths: [폴더.path]))`
- 경로 복사: 항목 우클릭이면 선택 경로들, 빈 곳이면 `targetedURL()`의 경로를 `FinderPaths.copyString`으로 만든다. `NSPasteboard.general.clearContents()` 뒤 `setString(_:forType: .string)`

- [ ] **Step 2: 빌드와 전체 테스트**

Run: `xcodegen generate && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -scheme Shims test`
Expected: `** TEST SUCCEEDED **` (확장 타깃도 빌드됨)

- [ ] **Step 3: 커밋** — `git commit -m "Finder 보강: 확장에 빈 곳·항목 메뉴 연결"`

### Task 6: 실제 앱에서 확인

사용자 확인이 필요한 단계다. 앱을 이 브랜치로 빌드해 실행한 뒤 사용자에게 아래를 부탁하고, 결과를 스펙의 "확인 결과"와 "확인하지 않은 것"에 적는다. 상태는 "구현됨"으로 바꾼다.

- [ ] 폴더 창 빈 곳 우클릭: 세 메뉴가 보임. 새 텍스트 파일이 만들어져 선택됨, 터미널이 그 폴더에서 열림(`pwd`), 경로가 복사됨
- [ ] 폴더 하나 우클릭: 세 메뉴. 파일 우클릭: 경로 복사만, NFC·Zip 메뉴는 그대로
- [ ] 설정에서 항목 하나를 끄면 그 메뉴만 사라지고, shim을 끄면 세 메뉴가 모두 사라짐
- [ ] 바탕화면 빈 곳 우클릭 결과
- [ ] 커밋: `git commit -m "Finder 보강 스펙: 실제 앱 확인 결과"`
