# 백틱 고정 Shim 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** shim을 켜면 `~/Library/KeyBindings/DefaultKeyBinding.dict`에 표시된 한 줄을 넣어 한글 입력 상태에서 ₩ 키로 `` ` ``가 입력되게 하고, 끄면 그 줄만 뺀다.

**Architecture:** 텍스트만 다루는 순수 로직 `KeyBindingEdit`(줄 넣기·빼기·검사)와 파일 입출력 `BacktickInstaller`(심볼릭 링크, 백업, 원자적 쓰기, "Shims가 만든 파일" 기억)를 나누고, `BacktickShim`이 `activate()`/`deactivate()`에서 설치기를 부른다. 시스템 전체 입력을 바꾸는 shim이라 `Shim` 프로토콜에 `enabledByDefault`를 더해 처음 실행·업데이트 때 자동으로 켜지지 않게 한다.

**Tech Stack:** Swift 6, SwiftUI, Foundation `PropertyListSerialization`, Swift Testing, XcodeGen

**Spec:** [docs/specs/backtick.md](../specs/backtick.md)

## Global Constraints

- macOS 14.0 이상, Swift 6.0, ad-hoc 서명 (`project.yml` 기존 설정 유지, 새 의존성 없음)
- shim ID `backtick`, 이름 "백틱 고정", SF Symbol `chevron.left.forwardslash.chevron.right`
- 대상 파일 `~/Library/KeyBindings/DefaultKeyBinding.dict`, 백업 `DefaultKeyBinding.dict.shims-backup` (대상 파일과 같은 폴더)
- 표시 주석 `/* Shims: backtick */`, 넣는 줄은 정확히 `\t/* Shims: backtick */ "₩" = ("insertText:", "`");`
- 새 파일 내용은 정확히 `"{\n" + 넣는 줄 + "\n}\n"`
- 문구
  - 설정 상태: `적용됨` / `적용 안 됨: <이유>`
  - 이유: `파일 형식을 알 수 없음`, `₩에 이미 다른 바인딩이 있음`, `파일 링크가 깨져 있음`, `파일이 UTF-8이 아님`, `파일에 쓸 권한이 없음`, `파일을 쓰지 못함`
  - 안내 두 줄: `이미 열려 있는 앱은 다시 실행해야 적용됩니다`, `켜 둔 동안 ₩를 입력할 수 없습니다`
  - 메뉴바: `₩ → ` + "`" + ` 켜짐` / `₩ → ` + "`" + ` 적용 안 됨`
  - 버튼: `파일 위치 열기`
- 알림은 보내지 않는다
- 테스트는 실제 홈 폴더를 건드리지 않는다. 설치기는 폴더 경로와 `UserDefaults`를 주입받는다
- 테스트 실행: `xcodegen generate && xcodebuild -scheme Shims test -only-testing:ShimsTests/<Suite>`

## Review Focus

1. 줄바꿈이 CRLF인 파일 → 넣고 빼면 원래 바이트와 같아야 한다 (Task 2 `roundTripCRLF`)
2. `{` 앞에 주석이 있는 파일(`/* my bindings */\n{ … }`) → 주석 뒤의 `{` 바로 뒤에 넣는다 (Task 2 `insertsAfterLeadingComment`)
3. 표시된 줄이 두 번 들어 있는 파일(다른 Mac에서 복사해 오는 등) → 켜기는 그대로 두고, 끄기는 둘 다 뺀다 (Task 2 `removesAllMarkedLines`)
4. `~/Library/KeyBindings` 폴더 자체가 dotfiles 심볼릭 링크 → 링크가 유지되고 대상 폴더의 파일이 고쳐진다 (Task 3 `directorySymlinkIsKept`)
5. 이미 쓰던 사용자가 이 shim이 들어간 버전으로 업데이트하거나 처음 실행 → 백틱 고정이 꺼진 채로 나와 ₩ 입력이 그대로다 (Task 1 테스트)

---

### Task 1: 기본으로 꺼진 shim 지원

`ShimRegistry`는 처음 실행할 때 모든 shim을 켜고, 업데이트로 생긴 shim도 켠다. 백틱 고정이 그렇게 켜지면 사용자가 모르는 새 ₩ 입력이 막히므로 shim마다 기본값을 둔다. 스펙에 없던 결정이라 같은 커밋에서 스펙에 이유를 적는다.

**Files:**
- Modify: `Sources/Shims/Core/Shim.swift`
- Modify: `Sources/Shims/Core/ShimRegistry.swift` (`init`)
- Modify: `docs/specs/backtick.md` ("사용자 동작"에 "기본으로 꺼짐" 항목과 바뀐 이유)
- Test: `Tests/ShimsTests/ShimRegistryDefaultTests.swift`

**Interfaces:**
- Produces: `Shim.enabledByDefault: Bool` (기본 구현 `true`)

- [ ] **Step 1: 실패하는 테스트 작성**

테스트용 `final class FakeShim: Shim`(id·enabledByDefault를 받음, 뷰는 `AnyView(EmptyView())`)과 격리된 `UserDefaults(suiteName: UUID().uuidString)`, 기존 `ShimRegistryFinderExtensionTests`의 가짜 `FinderExtensionControl`을 쓴다.

```swift
@Test func firstLaunchSkipsDefaultOffShims() {
    let registry = makeRegistry([FakeShim("nfc"), FakeShim("backtick", enabledByDefault: false)], defaults: defaults)
    #expect(registry.enabledIDs == ["nfc"])
}

@Test func updateDoesNotEnableNewDefaultOffShim() {
    defaults.set(["nfc"], forKey: "enabledShimIDs")
    defaults.set(["nfc"], forKey: "knownShimIDs")
    let registry = makeRegistry([FakeShim("nfc"), FakeShim("zip"), FakeShim("backtick", enabledByDefault: false)], defaults: defaults)
    #expect(registry.enabledIDs == ["nfc", "zip"])
    #expect(Set(defaults.stringArray(forKey: "knownShimIDs")!) == ["nfc", "zip", "backtick"])
}

@Test func defaultOffShimGetsDeactivateAtLaunch() {
    let backtick = FakeShim("backtick", enabledByDefault: false)
    _ = makeRegistry([backtick], defaults: defaults)
    #expect(backtick.deactivateCount == 1 && backtick.activateCount == 0)
}
```

- [ ] **Step 2: 실패 확인**

Run: `xcodegen generate && xcodebuild -scheme Shims test -only-testing:ShimsTests/ShimRegistryDefaultTests`
Expected: 컴파일 실패 (`enabledByDefault` 없음)

- [ ] **Step 3: 구현**

`Shim`에 `var enabledByDefault: Bool { get }`과 기본 구현 `true`를 더한다. `ShimRegistry.init`에서 처음 실행(`allIDs`)과 새 shim(`allIDs.subtracting(known)`) 모두 `enabledByDefault`가 true인 shim만 켠다. `knownShimIDs`에는 꺼진 채 등록된 shim도 넣는다 (다음 실행에서 다시 "새 shim"으로 보지 않게).

- [ ] **Step 4: 통과 확인** — Step 2 명령, 그리고 `ShimRegistryFinderExtensionTests`도 통과

- [ ] **Step 5: 스펙 수정 후 커밋**

`docs/specs/backtick.md` "사용자 동작" 맨 앞에 추가: "처음 실행하거나 업데이트로 이 shim이 생겨도 꺼진 채로 나온다. 다른 shim과 달리 켜면 시스템 전체에서 ₩ 입력이 막히므로 사용자가 직접 켜야 한다. (구현 계획 단계에서 `ShimRegistry`가 새 shim을 자동으로 켜는 것을 발견하고 더함)"

```bash
git add Sources/Shims/Core/Shim.swift Sources/Shims/Core/ShimRegistry.swift Tests/ShimsTests/ShimRegistryDefaultTests.swift docs/specs/backtick.md
git commit -m "shim별 기본 켜짐 설정 추가 (백틱 고정은 기본으로 꺼짐)"
```

### Task 2: KeyBindingEdit (텍스트 넣기·빼기)

**Files:**
- Create: `Sources/Shims/Shims/Backtick/KeyBindingEdit.swift`
- Test: `Tests/ShimsTests/KeyBindingEditTests.swift`

**Interfaces:**
- Produces:
  - `enum BacktickError: Error, Equatable, Sendable { case unknownFormat, conflict, brokenLink, notUTF8, permissionDenied, writeFailed }`와 `var message: String` (Global Constraints의 이유 문구 순서대로)
  - `enum KeyBindingEdit`
    - `static let marker: String`, `static let markedLine: String`, `static let newFileContents: String`
    - `static func containsMarkedLine(_ text: String) -> Bool`
    - `static func inserting(into text: String) throws(BacktickError) -> String`: 이미 있으면 `text` 그대로
    - `static func removing(from text: String) -> String`: 없으면 `text` 그대로
    - `static func hasNoBindings(_ text: String) -> Bool`: plist로 읽은 결과가 빈 사전이면 true

- [ ] **Step 1: 실패하는 테스트 작성**

```swift
let original = "/* mine */\n{\n    \"^w\" = \"deleteWordBackward:\";\n}\n"

@Test func insertsAfterLeadingComment() throws {
    let result = try KeyBindingEdit.inserting(into: original)
    #expect(result == "/* mine */\n{\n" + KeyBindingEdit.markedLine + "\n    \"^w\" = \"deleteWordBackward:\";\n}\n")
}
@Test func roundTripIsByteExact() throws {
    #expect(KeyBindingEdit.removing(from: try KeyBindingEdit.inserting(into: original)) == original)
}
@Test func roundTripCRLF() throws {
    let crlf = "{\r\n  \"^w\" = \"deleteWordBackward:\";\r\n}\r\n"
    #expect(KeyBindingEdit.removing(from: try KeyBindingEdit.inserting(into: crlf)) == crlf)
}
@Test func insertIsIdempotent() throws {
    let once = try KeyBindingEdit.inserting(into: original)
    #expect(try KeyBindingEdit.inserting(into: once) == once)
}
@Test func removesAllMarkedLines() {
    let twice = "{\n" + KeyBindingEdit.markedLine + "\n" + KeyBindingEdit.markedLine + "\n}\n"
    #expect(KeyBindingEdit.removing(from: twice) == "{\n}\n")
}
@Test func removesMovedMarkedLine() {
    let moved = "{\n  \"^w\" = \"deleteWordBackward:\";\n" + KeyBindingEdit.markedLine + "\n}\n"
    #expect(KeyBindingEdit.removing(from: moved) == "{\n  \"^w\" = \"deleteWordBackward:\";\n}\n")
}
@Test func rejectsExistingWonBinding() {
    #expect(throws: BacktickError.conflict) { try KeyBindingEdit.inserting(into: "{ \"₩\" = (\"insertText:\", \"₩\"); }") }
    #expect(throws: BacktickError.conflict) { try KeyBindingEdit.inserting(into: "{ \"\\U20A9\" = \"noop:\"; }") }
}
@Test func commentedOutWonIsNotAConflict() throws {
    _ = try KeyBindingEdit.inserting(into: "{\n  /* \"₩\" = \"noop:\"; */\n}\n")
}
@Test func rejectsUnknownFormats() {
    for text in ["", "<?xml version=\"1.0\"?><plist><dict/></plist>", "{ \"a\" = ", "( \"a\" )"] {
        #expect(throws: BacktickError.unknownFormat) { try KeyBindingEdit.inserting(into: text) }
    }
}
@Test func resultParsesWithBinding() throws {
    let result = try KeyBindingEdit.inserting(into: original)
    let dict = try PropertyListSerialization.propertyList(from: Data(result.utf8), format: nil) as! [String: Any]
    #expect(dict["₩"] as? [String] == ["insertText:", "`"])
    #expect(dict["^w"] as? String == "deleteWordBackward:")
}
@Test func newFileContents() {
    #expect(KeyBindingEdit.newFileContents == "{\n\t/* Shims: backtick */ \"₩\" = (\"insertText:\", \"`\");\n}\n")
    #expect(KeyBindingEdit.hasNoBindings(KeyBindingEdit.removing(from: KeyBindingEdit.newFileContents)))
}
```

- [ ] **Step 2: 실패 확인**

Run: `xcodegen generate && xcodebuild -scheme Shims test -only-testing:ShimsTests/KeyBindingEditTests`
Expected: 컴파일 실패

- [ ] **Step 3: 구현**

규칙 (스펙 "파일 병합 규칙"):
- `inserting`
  1. 원본을 `PropertyListSerialization`으로 읽어 `[String: Any]`가 아니면 `unknownFormat`
  2. 키 `"₩"`가 있으면 `conflict`. plist 파서가 `\U20A9` 이스케이프와 주석을 처리하므로 텍스트 검색은 하지 않는다
  3. 공백, `/* */` 주석, `//` 주석을 건너뛴 첫 글자가 `{`가 아니면 `unknownFormat` (XML도 여기서 거른다)
  4. 그 `{` 바로 뒤에 `"\n" + markedLine`을 넣는다
  5. 결과를 다시 읽어 `"₩"`가 `["insertText:", "`"]`가 아니면 `unknownFormat`
- `removing`: `marker`를 포함한 줄을 앞의 줄바꿈 하나(`\n` 또는 `\r\n`)와 함께 지운다. 그래서 넣기·빼기를 거치면 바이트가 원래대로 돌아온다

- [ ] **Step 4: 통과 확인** — Step 2 명령

- [ ] **Step 5: 커밋**

```bash
git add Sources/Shims/Shims/Backtick/KeyBindingEdit.swift Tests/ShimsTests/KeyBindingEditTests.swift
git commit -m "백틱 고정: 키 바인딩 파일 줄 넣기·빼기"
```

### Task 3: BacktickInstaller (파일 입출력)

**Files:**
- Create: `Sources/Shims/Shims/Backtick/BacktickInstaller.swift`
- Test: `Tests/ShimsTests/BacktickInstallerTests.swift`

**Interfaces:**
- Consumes: `KeyBindingEdit`, `BacktickError` (Task 2)
- Produces:
  - `struct BacktickInstaller: Sendable`
    - `init(directory: String = NSHomeDirectory() + "/Library/KeyBindings", defaults: UserDefaults = .standard)`
    - `var filePath: String` (`directory + "/DefaultKeyBinding.dict"`)
    - `func install() throws(BacktickError)`
    - `func uninstall() throws(BacktickError)`
  - UserDefaults 키 `backtick.createdFile` (Bool)

- [ ] **Step 1: 실패하는 테스트 작성**

각 테스트는 `makeTempDir()`의 `KeyBindings` 하위 폴더와 격리된 `UserDefaults`를 쓴다.

```swift
@Test func createsFileAndFolder_thenDeletesFile() throws {
    try installer.install()
    #expect(read(installer.filePath) == KeyBindingEdit.newFileContents)
    try installer.uninstall()
    #expect(!FileManager.default.fileExists(atPath: installer.filePath))
    #expect(FileManager.default.fileExists(atPath: dir))      // 폴더는 남김
}
@Test func mergesExistingFile_backupOnce_restoresBytes() throws {
    write(installer.filePath, original)
    try installer.install()
    #expect(read(dir + "/DefaultKeyBinding.dict.shims-backup") == original)
    try installer.uninstall()
    #expect(read(installer.filePath) == original)            // 파일은 남김
    write(installer.filePath, original + "// edited\n")
    try installer.install()
    #expect(read(dir + "/DefaultKeyBinding.dict.shims-backup") == original)   // 백업 덮어쓰지 않음
}
@Test func installTwiceUninstallTwiceIsSafe() throws { /* 두 번씩 불러도 예외 없음, 결과는 한 번과 같음 */ }
@Test func refusalLeavesFileUntouched() {
    write(installer.filePath, "{ \"₩\" = \"noop:\"; }")
    #expect(throws: BacktickError.conflict) { try installer.install() }
    #expect(read(installer.filePath) == "{ \"₩\" = \"noop:\"; }")
    #expect(!FileManager.default.fileExists(atPath: dir + "/DefaultKeyBinding.dict.shims-backup"))
}
@Test func fileSymlinkIsKept() throws {
    write(dotfiles + "/kb.dict", original); symlink(dotfiles + "/kb.dict", installer.filePath)
    try installer.install()
    #expect(isSymlink(installer.filePath))
    #expect(read(dotfiles + "/kb.dict").contains(KeyBindingEdit.marker))
    #expect(FileManager.default.fileExists(atPath: dotfiles + "/kb.dict.shims-backup"))
}
@Test func directorySymlinkIsKept() throws {
    makeDir(dotfiles + "/KeyBindings"); symlink(dotfiles + "/KeyBindings", dir)
    try installer.install()
    #expect(isSymlink(dir))
    #expect(read(dotfiles + "/KeyBindings/DefaultKeyBinding.dict") == KeyBindingEdit.newFileContents)
}
@Test func brokenSymlinkIsRefused() {
    symlink(dotfiles + "/missing.dict", installer.filePath)
    #expect(throws: BacktickError.brokenLink) { try installer.install() }
}
@Test func nonUTF8IsRefused() { /* 0xFF 0xFE 바이트 파일 → notUTF8 */ }
@Test func readOnlyFileIsRefused() { /* chmod 0o444 → permissionDenied, 내용 그대로 */ }
@Test func userCreatedFileIsNotDeleted() throws {
    write(installer.filePath, "{\n}\n")
    try installer.install(); try installer.uninstall()
    #expect(read(installer.filePath) == "{\n}\n")
}
```

- [ ] **Step 2: 실패 확인**

Run: `xcodegen generate && xcodebuild -scheme Shims test -only-testing:ShimsTests/BacktickInstallerTests`
Expected: 컴파일 실패

- [ ] **Step 3: 구현**

- 링크 처리: `lstat`으로 링크면 `realpath`로 대상을 구하고, 대상이 없으면 `brokenLink`. 이후 읽기·쓰기·백업은 대상 경로 기준이다. 폴더 링크는 경로를 그대로 써도 따라간다
- 파일이 없으면 폴더를 만들고(`createDirectory(withIntermediateDirectories:)`, 이미 있으면 그대로) `newFileContents`를 쓴 뒤 `backtick.createdFile = true`
- 파일이 있으면 UTF-8로 못 읽으면 `notUTF8` → `KeyBindingEdit.inserting` → 결과가 원본과 같으면 끝. 아니면 `createdFile`이 아니고 백업이 없을 때만 원본 바이트를 백업한 뒤 `Data.write(to:options: .atomic)`로 대상 경로에 쓴다
- 쓰기 오류: `EACCES`/`EPERM`(Cocoa `NSFileWriteNoPermissionError` 포함)이면 `permissionDenied`, 그 밖은 `writeFailed`. 쓰기 전에 `access(W_OK)`로 확인해 백업만 남는 일을 막는다
- `uninstall`: 파일이 없으면 끝. `removing` 결과가 원본과 같으면 끝. `createdFile`이고 `hasNoBindings`면 파일을 지우고 키를 지운다. 아니면 결과를 원자적으로 쓴다

- [ ] **Step 4: 통과 확인** — Step 2 명령

- [ ] **Step 5: 커밋**

```bash
git add Sources/Shims/Shims/Backtick/BacktickInstaller.swift Tests/ShimsTests/BacktickInstallerTests.swift
git commit -m "백틱 고정: 키 바인딩 파일 설치·제거"
```

### Task 4: BacktickShim, 화면, 등록, README

**Files:**
- Create: `Sources/Shims/Shims/Backtick/BacktickShim.swift`
- Create: `Sources/Shims/Shims/Backtick/BacktickViews.swift`
- Modify: `Sources/Shims/App/AppDelegate.swift` (`ZipShim()` 다음에 `BacktickShim()`)
- Modify: `README.md` ("Shim 목록"에 "백틱 고정" 절: 하는 일, 한계 세 가지, Shims를 켜 둔 채 지웠을 때 파일에서 `/* Shims: backtick */` 줄을 지우는 방법)
- Modify: `docs/specs/backtick.md` (상태: 구현됨, 코드 경로에서 "(예정)" 제거, 계획 링크에서 "(작성 예정)" 제거)
- Test: `Tests/ShimsTests/BacktickShimTests.swift`

**Interfaces:**
- Consumes: `BacktickInstaller`, `BacktickError` (Task 3), `Shim.enabledByDefault` (Task 1)
- Produces:
  - `enum BacktickStatus: Equatable { case off, applied, notApplied(BacktickError) }`와 `var menuText: String`, `var settingsText: String?` (`off`이면 nil)
  - `@MainActor @Observable final class BacktickShim: Shim`: `init(installer: BacktickInstaller = BacktickInstaller())`, `private(set) var status: BacktickStatus`, `enabledByDefault = false`

- [ ] **Step 1: 실패하는 테스트 작성**

```swift
@Test func activateAppliesAndDeactivateRemoves() {
    let shim = BacktickShim(installer: tempInstaller)
    shim.activate()
    #expect(shim.status == .applied)
    #expect(shim.status.menuText == "₩ → ` 켜짐")
    #expect(shim.status.settingsText == "적용됨")
    shim.deactivate()
    #expect(shim.status == .off)
    #expect(!FileManager.default.fileExists(atPath: tempInstaller.filePath))
}
@Test func refusalShowsReason() {
    write(tempInstaller.filePath, "{ \"₩\" = \"noop:\"; }")
    let shim = BacktickShim(installer: tempInstaller)
    shim.activate()
    #expect(shim.status == .notApplied(.conflict))
    #expect(shim.status.menuText == "₩ → ` 적용 안 됨")
    #expect(shim.status.settingsText == "적용 안 됨: ₩에 이미 다른 바인딩이 있음")
}
@Test func isOffByDefault() { #expect(!BacktickShim(installer: tempInstaller).enabledByDefault) }
```

- [ ] **Step 2: 실패 확인**

Run: `xcodegen generate && xcodebuild -scheme Shims test -only-testing:ShimsTests/BacktickShimTests`
Expected: 컴파일 실패

- [ ] **Step 3: 구현**

- `BacktickShim`: id `backtick`, name `백틱 고정`, summary `한글 입력 중에도 ₩ 키로 백틱(`)을 입력합니다.`. `activate()`는 `install()` 결과를 `status`로, `deactivate()`는 `uninstall()` 후 `.off`. 제거 실패는 `notApplied(error)`로 남긴다
- `BacktickMenuView`: `status.menuText` 한 줄 (`.caption`, 적용 안 됨은 `.orange`)
- `BacktickSettingsView`: 상태 문구, 안내 두 줄(`.caption`, `.secondary`), `파일 위치 열기` 버튼. 파일이 있으면 `NSWorkspace.shared.activateFileViewerSelecting([url])`, 없으면 폴더를, 폴더도 없으면 `~/Library`를 연다

- [ ] **Step 4: 전체 테스트 통과 확인**

Run: `xcodegen generate && xcodebuild -scheme Shims test`
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 5: 커밋**

```bash
git add Sources/Shims/Shims/Backtick Sources/Shims/App/AppDelegate.swift Tests/ShimsTests/BacktickShimTests.swift README.md docs/specs/backtick.md
git commit -m "백틱 고정 shim 추가"
```

### Task 5: 실제 앱에서 확인

실제 홈 폴더의 파일을 바꾸는 단계다. 시작 전에 사용자에게 알리고, 끝나면 원래 상태(이 Mac은 `~/Library/KeyBindings` 폴더 없음)로 돌아왔는지 확인한다.

**Files:**
- Modify: `docs/specs/backtick.md` ("확인 결과", "확인하지 않은 것" 절 추가)

- [ ] **Step 1:** 앱을 빌드해 실행하고, 설정에서 백틱 고정이 꺼진 채로 나오는지 본다
- [ ] **Step 2:** 켠 뒤 `~/Library/KeyBindings/DefaultKeyBinding.dict` 내용이 `newFileContents`와 같고, 설정에 `적용됨`과 안내 두 줄, 메뉴바에 `₩ → ` + "`" + ` 켜짐`이 보이는지 확인한다
- [ ] **Step 3:** 사용자에게 확인을 부탁한다. TextEdit·메모·VS Code를 다시 실행하기 전과 후에 한글 입력 상태에서 ₩ 키를 눌러 본다 (기대: 다시 실행 전 ₩, 다시 실행 후 `)
- [ ] **Step 4:** 끈 뒤 파일이 지워졌는지 확인하고, 사용자에게 앱을 다시 실행해 ₩가 돌아오는지 확인을 부탁한다
- [ ] **Step 5:** 결과를 스펙에 적는다. VS Code에서 안 되면 "이 방식의 한계"에 더한다

```bash
git add docs/specs/backtick.md
git commit -m "백틱 고정 스펙: 실제 앱 확인 결과"
```
