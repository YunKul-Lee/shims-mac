# Shims

macOS의 불편한 점을 고치는 작은 도구("shim")들을 PowerToys처럼 하나의 메뉴바 앱에 모은 개인 프로젝트. 수익화 목적 아님.

## 기본 정보

- 앱 이름: Shims
- 저장소: https://github.com/YunKul-Lee/shims-mac
- 번들 ID: `io.github.yunkul-lee.shims`
- 확장 번들 ID 규칙: 본체 ID 뒤에 붙임 (예: `io.github.yunkul-lee.shims.FinderSync`)
- 배포: App Store 밖 (GitHub 릴리스). 당분간 Apple Developer Program 없이 진행

## 개발 환경

- 편집기: VS Code + SweetPad 확장 (Xcode는 툴체인·SDK·서명용으로만 설치)
- 프로젝트 생성: XcodeGen (`project.yml`로 관리, `.xcodeproj`는 생성물이므로 커밋하지 않음)
- 언어/UI: Swift, SwiftUI. 메뉴바 아이콘과 창만 AppKit(`NSStatusItem` + `NSPopover`)
  - `MenuBarExtra`는 다른 앱을 클릭하면 창을 닫아 Finder에서 끌어다 놓을 수 없어서 쓰지 않음
- Dock 아이콘 숨김: `LSUIElement = YES`

## 구조 원칙

- 기능 하나 = shim 하나. 모든 shim은 공통 프로토콜을 따른다
  (이름, 아이콘, 켜기/끄기, 설정 화면)
- 설정 화면에서 shim 목록과 토글을 제공하고, 켜진 shim만 메뉴바 메뉴에 표시
- 여러 shim이 함께 쓰는 로직(예: NFC 정규화)은 공통 코어로 분리

## 스펙 관리

- 새 shim이나 큰 기능은 `docs/specs/<shim>.md` 스펙을 먼저 쓰고, 사용자 승인을 받은 뒤 구현한다
  - 스펙에 담을 것: 목적, 사용자 동작(입력·출력), 범위 밖인 것, 예외 상황, 완료 기준
  - superpowers `brainstorming`의 기본 저장 경로 대신 이 경로를 쓴다
- 구현 계획은 `docs/plans/<shim>.md`에 둔다 (superpowers `writing-plans`의 기본 저장 경로 대신). 스펙과 계획은 서로 링크한다
- 구현 중 스펙과 달라지면 같은 커밋에서 스펙 문서도 고친다. 구현에 맞추려고 몰래 고치지 말고, 바뀐 이유를 적는다
- 작은 수정(버그 수정, 이름 변경 등)은 스펙 없이 진행해도 된다

## 버전 관리

- 버전은 `project.yml`의 `MARKETING_VERSION`(`0.X.Y`)과 `CURRENT_PROJECT_VERSION`(빌드 번호)에서만 고친다
  - shim이나 큰 기능이 늘면 `X`, 고치기만 하면 `Y`를 올린다. 빌드 번호는 릴리스마다 1씩 올린다
- 기능·수정을 main에 병합할 때 `CHANGELOG.md`의 `[다음]` 절에 적는다
- 릴리스는 main에서 `scripts/release.sh`로 한다 (태그 `vX.Y.Z`, GitHub 릴리스). 자세한 내용은 `docs/specs/release.md`

## 로드맵

### v1 — 윈도우와 파일 주고받기
1. **NFC Shim**: 한글 파일명 NFD → NFC 변환
   - 순서: 드래그 앤 드롭 → Finder 우클릭 → 감시 폴더(옵션)
   - 주의: 쓰는 중인 파일은 크기 변화가 멈출 때까지 대기, 클라우드 동기화 충돌,
     HFS+는 NFC로 바꿔도 다시 NFD로 저장됨, exFAT 등 외장 드라이브는 별도 확인
2. **Zip Shim**: NFC 파일명으로 압축, `.DS_Store`·`__MACOSX` 제외

### v2 이후
- 한/영 입력 상태 표시 — 보류: Input Source Pro·ShowyEdge 같은 기존 도구를 먼저 써 보고 정한다
- 가벼운 한/영 전환키 설정 — 보류: 키 감지에 손쉬운 사용·입력 모니터링 권한이 필요한데,
  ad-hoc 서명은 코드가 바뀐 빌드마다 권한이 풀린다. 자체 서명 인증서 등으로 서명 방식을 먼저 정한다

## 참고할 기존 도구

- nfd2nfc (Rust, 감시 기능 포함): https://github.com/elgar328/nfd2nfc
- BandiNamer (반디소프트)
- mac2win-zip: https://github.com/Wordbe/mac2win-zip
