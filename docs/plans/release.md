# 버전 관리와 릴리스 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 버전을 0.2.0 (2)로 올리고 CHANGELOG·AGENTS.md 규칙을 더한 뒤, 이 Mac에서 테스트·빌드·zip·태그·GitHub 릴리스를 하는 `scripts/release.sh`를 만든다.

**Architecture:** 버전은 `project.yml` 한 곳에서 관리한다. 릴리스 스크립트는 bash 하나로, 사전 조건 확인 → 테스트 → Release 빌드 → zip → 확인 질문 → 태그·릴리스 순서로 진행한다. 지난 커밋에 붙이는 소급 태그는 병합한 뒤 손으로 붙인다.

**Tech Stack:** bash, xcodebuild, XcodeGen, `/usr/libexec/PlistBuddy`, `ditto`, `gh`

**Spec:** [docs/specs/release.md](../specs/release.md)

## Global Constraints

- 버전 형식 `0.X.Y`, 태그 `vX.Y.Z`, zip `build/release/Shims-X.Y.Z.zip` (`build/`는 이미 git 무시 대상인지 확인)
- 이번 값: `MARKETING_VERSION: "0.2.0"`, `CURRENT_PROJECT_VERSION: "2"`
- CHANGELOG 제목 형식 `## [0.2.0] - 2026-12-18`, 맨 위 `## [다음]`, 묶음 `### 추가` / `### 바뀜` / `### 고침`
- 스크립트는 `set -euo pipefail`, 인자 없음, 멈출 때는 한국어 한 줄 이유와 함께 exit 1
- 밖으로 나가는 일(태그 푸시, 릴리스 생성)은 `y` 답에만 한다

## Review Focus

1. CHANGELOG에서 버전 절 본문을 뽑을 때 다음 `## [` 줄 직전에서 끊긴다. 마지막 절이어도 파일 끝까지 뽑힌다 (Task 2 Step 2의 `notes` 확인)
2. 로컬 main이 `origin/main`보다 앞서거나 뒤처지면 멈춘다. 푸시하지 않은 버전 커밋에 태그가 붙지 않게 하기 위해서다 (Task 2 조건)
3. 테스트가 실패하면 zip을 만들지 않는다 (`set -e`, Task 2)
4. 같은 버전 zip이 이미 있으면 덮어쓴다. 태그가 아직 없으니 이전 시도의 잔여물이다

---

### Task 1: 버전 0.2.0, CHANGELOG, AGENTS.md

**Files:**
- Modify: `project.yml` (두 버전 값)
- Create: `CHANGELOG.md`
- Modify: `AGENTS.md` ("버전 관리" 절, "스펙 관리" 다음)
- Modify: `README.md` ("설치" 절의 "아직 릴리스가 없습니다"를 릴리스 페이지 안내로)

- [ ] **Step 1:** `project.yml`을 0.2.0 / 2로 고친다
- [ ] **Step 2:** 빌드하고 두 Info.plist를 확인한다

Run: `xcodegen generate && xcodebuild -scheme Shims -configuration Release -derivedDataPath build/release/DerivedData build -quiet && for p in Shims.app/Contents/Info.plist Shims.app/Contents/PlugIns/ShimsFinderSync.appex/Contents/Info.plist; do /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' -c 'Print :CFBundleVersion' build/release/DerivedData/Build/Products/Release/$p; done`
Expected: `0.2.0`, `2`가 두 번

- [ ] **Step 3:** `CHANGELOG.md`를 쓴다. 0.1.0은 nfc.md·zip.md의 기능, 0.2.0은 backtick.md·finder-extras.md의 기능과 바뀐 점(shim별 기본 켜짐, 테스트 호스트에서 shim을 만들지 않음)을 적는다
- [ ] **Step 4:** AGENTS.md에 "버전 관리" 절을 더한다: 규칙 요약 3줄, "기능을 병합할 때 CHANGELOG `[다음]`에 적는다", 릴리스는 `scripts/release.sh`, 자세한 내용은 `docs/specs/release.md`
- [ ] **Step 5:** 커밋 — `git commit -m "버전 0.2.0, CHANGELOG와 버전 관리 규칙 추가"`

### Task 2: scripts/release.sh

**Files:**
- Create: `scripts/release.sh` (실행 권한)
- Modify: `README.md` ("빌드" 절 끝에 릴리스 한 줄)

- [ ] **Step 1: 스크립트 작성**

순서와 멈춤 문구:
1. 저장소 루트로 이동. `version`과 `build`를 `project.yml`에서 읽는다 (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION` 줄)
2. 조건 (하나라도 틀리면 멈춤)
   - 브랜치가 `main`인지 → `main 브랜치에서만 릴리스합니다 (지금: <브랜치>)`
   - 작업 트리가 깨끗한지 (`git status --porcelain`) → `커밋하지 않은 변경이 있습니다`
   - `git fetch origin main` 뒤 `HEAD == origin/main`인지 → `origin/main과 다릅니다. 푸시하거나 받아 오세요`
   - 태그가 로컬과 원격에 모두 없는지 → `태그 v<버전>이 이미 있습니다`
   - CHANGELOG에 `## [<버전>]` 줄이 있는지 → `CHANGELOG.md에 [<버전>] 절이 없습니다`
3. `xcodegen generate`, 전체 테스트 `xcodebuild -scheme Shims test -quiet`
4. Release 빌드 (Task 1 Step 2와 같은 `-derivedDataPath build/release/DerivedData`)
5. `ditto -c -k --keepParent <앱> build/release/Shims-<버전>.zip`
6. CHANGELOG에서 그 버전 절 본문을 `build/release/notes-<버전>.md`로 뽑는다 (제목 줄 다음부터, 다음 `## [` 줄 직전까지)
7. 요약 출력 (버전, 빌드, zip 경로와 크기, 커밋) 후 `태그 v<버전>을 푸시하고 GitHub 릴리스를 만들까요? [y/N]`
8. `y`면 `git tag -a v<버전> -m "Shims <버전>"`, `git push origin v<버전>`, `gh release create v<버전> <zip> --title "Shims <버전>" --notes-file <notes>`. 아니면 `zip만 만들었습니다: <경로>`

- [ ] **Step 2: 멈춤 확인 (이 브랜치에서)**

Run: `bash scripts/release.sh`
Expected: `main 브랜치에서만 릴리스합니다 (지금: spec/release)`, exit 1, `build/release/Shims-0.2.0.zip` 없음

본문 뽑기 확인: 스크립트의 뽑기 부분을 함수로 두고 `RELEASE_NOTES_ONLY=0.1.0 bash scripts/release.sh`처럼 환경 변수로 그 함수만 실행해 볼 수 있게 한다.
Run: `RELEASE_NOTES_ONLY=0.1.0 bash scripts/release.sh` 와 `RELEASE_NOTES_ONLY=0.2.0 bash scripts/release.sh`
Expected: 각 버전 절 본문만 나오고, 다른 절 제목이 섞이지 않음

- [ ] **Step 3:** README "빌드" 절 끝에 `릴리스: main에서 scripts/release.sh (자세한 순서는 docs/specs/release.md)` 한 줄
- [ ] **Step 4:** 커밋 — `git commit -m "릴리스 스크립트 추가"`

### Task 3: 병합 뒤 태그와 첫 릴리스 (사용자 확인 필요)

브랜치를 main에 병합하고 푸시하는 것, 태그를 원격에 올리는 것, 릴리스를 만드는 것은 모두 사용자에게 묻고 한다.

- [ ] `git tag -a v0.1.0 22ce917 -m "Shims 0.1.0"` 후 `git push origin v0.1.0`
- [ ] main에서 `bash scripts/release.sh` → 조건 통과, 테스트·빌드·zip, 질문에 사용자 답에 따라 v0.2.0 태그와 릴리스
- [ ] 스펙 상태를 "구현됨"으로 바꾸고 결과를 적어 커밋·푸시
