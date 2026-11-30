# Zip Shim 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Finder 우클릭 "윈도우용으로 압축"으로 NFC 이름·UTF-8 표시가 붙고 맥 전용 파일이 빠진 zip을 만든다.

**Architecture:** 순수 로직 세 단계(이름 정하기 `ZipNaming` → 담을 항목 모으기 `ZipCollector` → 쓰기 `ZipArchiver`)를 `Sources/Shims/Shims/Zip/`에 두고, `ZipShim`이 `shims://zip/compress` 요청을 받아 백그라운드에서 돌린다. Finder 확장 켜고 끄기는 `NFCShim`에서 `ShimRegistry`로 옮겨 두 shim이 함께 쓴다.

**Tech Stack:** Swift 6, SwiftUI, ZIPFoundation (SwiftPM), Swift Testing, XcodeGen

**Spec:** [docs/specs/zip.md](../specs/zip.md)

## Global Constraints

- macOS 14.0 이상, Swift 6.0, ad-hoc 서명 (`project.yml` 기존 설정 유지)
- 파일·폴더 이름을 NFC로 쓸 때는 POSIX(`open`, `mkdir`, `rename`/`renamex_np`)만 쓴다. `FileManager`·`fopen`에 NFC 이름을 넘기면 NFD로 분해된다
- NFC 여부는 UTF-8 바이트로 비교한다 (`UnicodeNormalization.isNFC`). `String ==` 금지
- 테스트 픽스처도 POSIX로 만든다 (`NFCRenamerTests`의 `touch`/`makeDir`처럼)
- shim ID `zip`, 이름 "윈도우용 압축", 메뉴 "윈도우용으로 압축", URL `shims://zip/compress?path=…`
- 문구: 성공 `<zip 이름> 만듦 · N개 파일 · .DS_Store 등 M개 제외` (링크가 있으면 ` · 링크 K개 제외` 추가), 실패 `<zip 이름>을 만들지 못함: <원인>`, 빈 입력 `담을 파일이 없음`, 메뉴바 진행 `압축 중: <zip 이름>`
- 테스트 실행: `xcodegen generate && xcodebuild -scheme Shims test -only-testing:ShimsTests/<Suite>`

## Review Focus

1. Finder가 넘긴 경로의 마지막 이름이 디스크에서 NFD → zip 맨 위 항목 이름과 zip 파일 이름이 NFC여야 한다 (Task 2, 3 테스트)
2. 같은 폴더에 `Archive.zip`이 이미 있음 → 덮어쓰지 않고 `Archive 2.zip` (Task 3 테스트, `renamex_np(RENAME_EXCL)`)
3. 다른 폴더에서 고른 같은 이름 두 개 → 두 번째가 `a 2.txt`로 들어감 (Task 2 테스트)
4. 쓰기 중 실패(읽을 수 없는 파일) → 숨김 임시 파일도 zip도 남지 않음 (Task 3 테스트)
5. 처음 실행 사용자가 예전 버전에서 NFC shim을 꺼서 확장이 꺼져 있던 상태 → 이전 플래그를 넘겨받아 NFC나 Zip을 켜면 확장이 돌아옴 (Task 4 테스트)

---

### Task 1: ZIPFoundation 추가와 동작 확인

스펙이 "구현 첫 단계에서 확인"이라고 정한 단계다. 여기서 실패하면 멈추고 사용자에게 알린다 (직접 구현으로 갈지 결정).

**Files:**
- Modify: `project.yml` (최상위 `packages:`, `Shims` 타깃 `dependencies:`)
- Create: `Tests/ShimsTests/ZipTestSupport.swift`
- Create: `Tests/ShimsTests/ZIPFoundationProbeTests.swift`

**Interfaces:**
- Produces (테스트 전용, 이후 Task가 씀):
  - `struct CentralEntry { let nameBytes: [UInt8]; let flags: UInt16 }`, `var name: String`(UTF-8 디코드)
  - `func readCentralDirectory(_ zipPath: String) throws -> [CentralEntry]` — EOCD(`0x06054b50`)를 끝에서 찾고, 중앙 디렉터리 헤더(`0x02014b50`)를 돈다. flags는 오프셋 8, 이름 길이 28, extra 30, comment 32, 이름은 46부터. ZIP64 EOCD는 다루지 않아도 된다(테스트 zip은 작다)
  - `touch(_:)`, `makeDir(_:)`, `makeTempDir()` — `NFCRenamerTests.swift`의 private 함수를 이 파일로 옮겨 internal로 만들고 그쪽은 이것을 쓴다

- [ ] **Step 1:** `project.yml`에 `packages: ZIPFoundation: { url: https://github.com/weichsel/ZIPFoundation, from: 0.9.19 }`, `Shims` 타깃에 `- package: ZIPFoundation` 추가, `xcodegen generate`
- [ ] **Step 2: 확인 테스트 작성**

```swift
@Test func zipFoundationKeepsNFCAndSetsUTF8Flag() throws {
    // ZIPFoundation Archive(url:accessMode: .create)에 ASCII 이름 임시 파일로 만들고
    // addEntry(with: "폴더/한글.txt"(NFC), type: .file, uncompressedSize:, provider:)로 넣는다
    let entries = try readCentralDirectory(zip)
    let entry = try #require(entries.first { $0.name.hasSuffix("한글.txt") })
    #expect(entry.nameBytes == Array("폴더/한글.txt".utf8))      // NFC 바이트 그대로
    #expect(entry.flags & 0x0800 != 0)
}
```

- [ ] **Step 3:** 실행. PASS면 계속. ASCII 이름 항목에 `0x800`이 없으면 그것도 기록한다(윈도우 해석은 같으므로 허용). 이 경우 스펙 "모든 항목에 UTF-8 표시"를 "ASCII가 아닌 이름에는 UTF-8 표시"로 고치고 이유를 적는다. 비ASCII 항목에 플래그가 없거나 바이트가 NFD로 바뀌면 FAIL → 멈추고 보고
- [ ] **Step 4: Commit** `Zip Shim: ZIPFoundation 추가, UTF-8 플래그 확인 테스트`

### Task 2: 담을 항목 모으기 (`ZipCollector`)

**Files:**
- Create: `Sources/Shims/Shims/Zip/ZipCollector.swift`
- Test: `Tests/ShimsTests/ZipCollectorTests.swift`

**Interfaces:**
- Produces:

```swift
struct ZipEntry: Equatable, Sendable {
    enum Kind: Sendable { case file, directory }
    let sourcePath: String   // 읽을 디스크 경로
    let entryPath: String    // zip 안 경로, NFC, 폴더는 "/"로 끝남
    let kind: Kind
}
struct ZipCollection: Equatable, Sendable {
    var entries: [ZipEntry]
    var excludedCount: Int    // .DS_Store, ._*, __MACOSX(폴더는 1개로 셈)
    var skippedLinkCount: Int
    var fileCount: Int { entries.filter { $0.kind == .file }.count }
}
enum ZipCollector {
    static func isExcluded(name: String) -> Bool
    static func collect(_ paths: [String]) throws(ZipError) -> ZipCollection
}
enum ZipError: Error, Equatable, Sendable {
    case nothingToArchive
    case unreadable(path: String)
    case writeFailed(message: String)
}
```

- `collect`: 하위는 `FileManager.contentsOfDirectory(atPath:)`(디스크 바이트 그대로)로 이름순 정렬해 재귀, 종류는 `lstat`. 심볼릭 링크는 세고 뺀다. 폴더를 못 읽으면 `.unreadable(path:)`. 결과에 파일이 0개이고 폴더도 0개면 `.nothingToArchive`
- 맨 위 이름 겹침: NFC 바이트 기준. 파일은 확장자 앞에 ` 2`(`a.txt` → `a 2.txt`), 폴더는 뒤에 ` 2`

- [ ] **Step 1: 실패하는 테스트 작성** (`ZipCollectorTests`)
  - `excludesMacOnlyFiles`: `.DS_Store`, `._a.txt`, `__MACOSX/x` 를 담은 폴더 → 이 셋이 entries에 없음, `excludedCount == 3`, `.gitignore`는 있음
  - `entryPathsAreNFC`: NFD 이름 폴더 `사진`(NFD) 안에 NFD 파일 → 모든 `entryPath.utf8`이 NFC 바이트, 첫 항목 `"사진/"`
  - `skipsSymlinks`: `symlink`로 만든 링크 → entries에 없음, `skippedLinkCount == 1`
  - `keepsEmptyFolder`: 빈 하위 폴더 `빈/` → `.directory` 항목 `"top/빈/"`
  - `renamesDuplicateTopLevelNames`: 서로 다른 폴더의 `a.txt` 두 개 → `["a.txt", "a 2.txt"]`
  - `onlyExcludedIsNothingToArchive`: `.DS_Store` 하나만 → `throws ZipError.nothingToArchive`
  - `unreadableFolderThrows`: `chmod 000` 폴더 → `.unreadable(path:)` (테스트 끝에 권한 복구)
- [ ] **Step 2:** 실행 → FAIL (`ZipCollector` 없음)
- [ ] **Step 3:** `ZipCollector.swift` 구현
- [ ] **Step 4:** 실행 → PASS
- [ ] **Step 5: Commit** `Zip Shim: 담을 항목 모으기`

### Task 3: zip 쓰기와 이름 정하기 (`ZipArchiver`)

**Files:**
- Create: `Sources/Shims/Shims/Zip/ZipArchiver.swift`
- Test: `Tests/ShimsTests/ZipArchiverTests.swift`

**Interfaces:**
- Consumes: `ZipCollector.collect`, `ZipEntry`, `ZipCollection`, `ZipError` (Task 2)
- Produces:

```swift
struct ZipResult: Equatable, Sendable {
    let zipPath: String
    let fileCount: Int
    let excludedCount: Int
    let skippedLinkCount: Int
}
enum ZipArchiver {
    /// 결과 zip 기본 이름(NFC): 하나면 "<이름>.zip", 여러 개면 "Archive.zip"
    static func baseName(for paths: [String]) -> String
    /// n == 1이면 base 그대로, 아니면 "<base에서 .zip 뺀 것> n.zip"
    static func candidateName(base: String, number: Int) -> String
    /// 첫 항목의 부모 폴더에 zip을 만든다
    static func archive(_ paths: [String]) throws(ZipError) -> ZipResult
}
```

- 쓰기: 출력 폴더에 `.shims-zip-<UUID>.tmp`로 만들고(ZIPFoundation, `.deflate`, 폴더 항목 포함, 수정 시각 보존), 다 쓰면 `renamex_np(tmp, 후보, RENAME_EXCL)`를 number 1, 2, 3…으로 `EEXIST`가 아닐 때까지 시도한다. 이 방식이라 존재 확인과 이름 붙이기 사이에 경쟁이 없고, NFC 이름이 그대로 저장된다
- 파일 읽기 실패 → `.unreadable(path:)`, 그 밖의 쓰기 실패(공간 부족 등) → `.writeFailed(message:)`. 실패하면 어느 경우든 임시 파일을 지운다

- [ ] **Step 1: 실패하는 테스트 작성** (`ZipArchiverTests`)
  - `namesSingleAndMultiple`: `baseName(["/x/보고서.pdf"]) == "보고서.pdf.zip"`, `baseName(["/x/a","/x/b"]) == "Archive.zip"`, `candidateName(base: "Archive.zip", number: 2) == "Archive 2.zip"`
  - `zipNameIsNFCOnDisk`: NFD 이름 폴더 `보고서`를 압축 → 출력 폴더의 `contentsOfDirectory` 중 `.zip`의 바이트가 `"보고서.zip"` NFC 바이트
  - `doesNotOverwrite`: `Archive.zip`이 이미 있을 때 두 개 압축 → `Archive 2.zip` 생김, 기존 파일 내용 그대로
  - `entriesHaveUTF8FlagAndNFCNames`: `readCentralDirectory`로 비ASCII 항목 전부 `flags & 0x800 != 0`, 이름 바이트 NFC, `.DS_Store` 없음
  - `roundTripsWithDitto`: 결과를 `/usr/bin/ditto -x -k`로 풀어 파일 내용(바이트)과 빈 폴더가 원본과 같음
  - `unreadableFileLeavesNothing`: `chmod 000` 파일 포함 → `throws .unreadable`, 출력 폴더에 `.zip`도 `.shims-zip-*.tmp`도 없음
  - `resultCounts`: `fileCount`, `excludedCount`, `skippedLinkCount`가 픽스처와 일치
- [ ] **Step 2:** 실행 → FAIL
- [ ] **Step 3:** `ZipArchiver.swift` 구현
- [ ] **Step 4:** 실행 → PASS
- [ ] **Step 5: Commit** `Zip Shim: zip 쓰기와 이름 정하기`

### Task 4: Finder 확장 켜고 끄기를 레지스트리로 옮기기

NFC 동작만 바뀌는 리팩터링이라 Zip shim과 따로 커밋한다.

**Files:**
- Modify: `Sources/Shims/Core/Shim.swift` (요구사항 추가)
- Modify: `Sources/Shims/Core/ShimRegistry.swift`
- Modify: `Sources/Shims/Core/FinderExtension.swift` (제어 프로토콜)
- Modify: `Sources/Shims/Shims/NFC/NFCShim.swift` (`restoreFinderExtension`/`disableFinderExtension`·관련 키 삭제)
- Modify: `docs/specs/nfc.md` "shim 켜기·끄기"
- Test: `Tests/ShimsTests/ShimRegistryFinderExtensionTests.swift`

**Interfaces:**
- Produces:

```swift
// Shim 프로토콜
var usesFinderExtension: Bool { get }          // extension 기본값 false, NFCShim·ZipShim은 true
// FinderExtension.swift
@MainActor protocol FinderExtensionControl: AnyObject {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool)
}
final class LiveFinderExtension: FinderExtensionControl   // 기존 FinderExtension.isEnabled/setEnabled 위임
// ShimRegistry
init(shims: [any Shim], defaults: UserDefaults = .standard,
     finderExtension: any FinderExtensionControl = LiveFinderExtension())
```

- 규칙 (`init` 끝과 `setEnabled` 끝에서 실행):
  - 켜진 shim 중 `usesFinderExtension`이 하나도 없고 확장이 켜져 있으면 → 키 `finderExtensionDisabledByShims`를 true로 두고 끈다
  - 하나라도 있고 그 키가 true면 → 키를 지우고 켠다. 사용자가 직접 끈 확장(키 없음)은 건드리지 않는다
  - 이전 키 `nfc.finderExtensionDisabledByShim`이 true면 새 키로 옮기고 이전 키를 지운다

- [ ] **Step 1: 실패하는 테스트 작성** (가짜 `FinderExtensionControl`, `UserDefaults(suiteName: UUID)`, `usesFinderExtension = true`인 가짜 shim 두 개)
  - `keepsExtensionWhileAnyUserIsOn`: 하나만 끄면 `setEnabled` 호출 없음
  - `disablesWhenAllUsersOff`: 둘 다 끄면 `isEnabled == false`, 키 true
  - `restoresOnlyWhenShimsDisabledIt`: 그 뒤 하나 켜면 다시 켜짐. 사용자가 직접 끈 상태(키 없음)에서 켜면 그대로 꺼짐
  - `migratesLegacyNFCFlag`: 이전 키 true, 확장 꺼짐, NFC 켜짐으로 시작 → 확장 켜짐, 두 키 모두 없음
- [ ] **Step 2:** 실행 → FAIL
- [ ] **Step 3:** 구현하고 `NFCShim`에서 옮긴 코드와 "지금 이 shim만 쓴다" 주석을 지운다. `nfc.md` "shim 켜기·끄기"를 새 규칙으로 고치고 바뀐 이유(Zip shim이 같은 확장을 씀)를 적는다
- [ ] **Step 4:** 전체 테스트 실행 → PASS (`xcodebuild -scheme Shims test`)
- [ ] **Step 5: Commit** `Finder 확장 켜고 끄기를 ShimRegistry로 옮김`

### Task 5: `ZipShim`, Finder 메뉴, 화면

**Files:**
- Create: `Sources/Shims/Shims/Zip/ZipShim.swift`, `Sources/Shims/Shims/Zip/ZipViews.swift`
- Create: `Sources/Shims/Settings/FinderExtensionRow.swift` (`NFCSettingsView`의 "Finder 우클릭 메뉴" `LabeledContent`를 옮겨 두 shim이 씀)
- Modify: `Sources/Shims/Shims/NFC/NFCViews.swift` (위 행을 `FinderExtensionRow()`로 교체)
- Modify: `Sources/Shims/App/AppDelegate.swift` (`ZipShim()` 등록)
- Modify: `Sources/ShimsFinderSync/FinderSync.swift`
- Test: `Tests/ShimsTests/ZipShimTests.swift`

**Interfaces:**
- Consumes: `ZipArchiver.archive`, `ZipResult`, `ZipError` (Task 3), `usesFinderExtension` (Task 4)
- Produces:

```swift
@MainActor @Observable final class ZipShim: Shim {
    // id "zip", name "윈도우용 압축", systemImage "doc.zipper",
    // summary "한글 파일명이 윈도우에서 깨지지 않고 .DS_Store 등이 빠진 zip을 만듭니다."
    enum Action { static let compress = "compress" }
    private(set) var inProgress: [String]          // 표시용 zip 이름 (baseName)
    private(set) var recent: [ZipOutcome]          // 최근 것이 앞, 최대 3개
    func compress(_ paths: [String])
}
enum ZipOutcome: Equatable, Sendable {
    case success(ZipResult)
    case failure(zipName: String, error: ZipError)
    var notificationText: String                    // Global Constraints의 문구
}
```

- `handle`: `action == compress`이고 경로가 있으면 `compress` → `Task.detached`에서 `ZipArchiver.archive`, 끝나면 `recent` 갱신과 `Notifier.post(title: name, body:)`
- `ZipError` 원인 문구: `.unreadable(path)` → `"<파일 이름>을 읽을 수 없음"`, `.writeFailed(message)` → message, `.nothingToArchive` → 알림 본문 전체가 `담을 파일이 없음`
- 메뉴바 뷰: `inProgress` 각각 `압축 중: <이름>` + `ProgressView().controlSize(.small)`, 그 아래 `recent`의 `notificationText`. 둘 다 없으면 "Finder에서 우클릭 → 윈도우용으로 압축"
- 설정 뷰: summary와 `FinderExtensionRow()`
- `FinderSync.menu(for:)`: 선택이 비어 있지 않으면 메뉴를 만들고, `NFCSelection.mayNeedConversion`이 true일 때만 NFC 항목, Zip 항목("윈도우용으로 압축", 아이콘 `doc.zipper`, `ShimURL.Request(shimID: "zip", action: "compress", paths:)`)은 항상

- [ ] **Step 1: 실패하는 테스트 작성** (`ZipShimTests`)
  - `notificationTexts`: `ZipOutcome.success(ZipResult(zipPath: "/x/보고서.zip", fileCount: 12, excludedCount: 3, skippedLinkCount: 0)).notificationText == "보고서.zip 만듦 · 12개 파일 · .DS_Store 등 3개 제외"`, 링크 2개면 끝에 ` · 링크 2개 제외`, `failure(zipName: "보고서.zip", error: .unreadable(path: "/x/a.txt"))` → `"보고서.zip을 만들지 못함: a.txt을 읽을 수 없음"`, `.nothingToArchive` → `"담을 파일이 없음"`
  - `handlesCompressRequest`: 임시 폴더 파일로 `handle(ShimURL.Request(shimID: "zip", action: "compress", paths: [p]))`가 true, 완료를 기다린 뒤(`recent`가 채워질 때까지 짧게 폴링) `recent.first`가 `.success`
  - `ignoresUnknownAction`: `action: "x"` → false
- [ ] **Step 2:** 실행 → FAIL
- [ ] **Step 3:** 구현 (위 파일 전부)
- [ ] **Step 4:** 전체 테스트 PASS, `xcodebuild -scheme Shims build` 성공
- [ ] **Step 5: Commit** `Zip Shim: Finder 메뉴와 메뉴바·설정 화면`

### Task 6: 문서와 실제 앱 확인

**Files:**
- Modify: `README.md` (Shim 목록 상태 → "Finder 우클릭", "### 윈도우용 압축" 절: 사용법, 빼는 파일, 이름 규칙, zip 이름을 나중에 바꾸면 NFC 메뉴로 고치라는 안내)
- Modify: `docs/specs/zip.md` (상태 → "구현됨", 확인 결과, 확인 못 한 것)

- [ ] **Step 1:** 앱 빌드·실행 후 스펙 "완료 기준 — 실제 앱에서 확인" 항목을 하나씩 확인한다. 4GB 파일은 `mkfile 5g`(희소 아님, 디스크 여유 확인)로 만들고 압축 → `ditto -x -k`로 풀어 `cmp`
- [ ] **Step 2:** 윈도우 탐색기 확인은 사용자에게 요청한다. 못 하면 스펙 "확인하지 않은 것"에 적는다
- [ ] **Step 3:** README·스펙 갱신
- [ ] **Step 4: Commit** `Zip Shim: README와 스펙 갱신`
