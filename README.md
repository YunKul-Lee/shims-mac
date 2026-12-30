# Shims

[![Release](https://img.shields.io/github/v/release/YunKul-Lee/shims-mac)](https://github.com/YunKul-Lee/shims-mac/releases/latest)

macOS의 소소한 불편함을 고치는 작은 도구("shim")들을 메뉴바 앱 하나에 모은 프로젝트입니다.
Windows의 PowerToys처럼, 필요한 shim만 켜서 씁니다.

> 개인 프로젝트이며 아직 초기 단계입니다.

## Shim 목록

| Shim | 하는 일 | 상태 |
| --- | --- | --- |
| **한글 파일명 변환** | macOS가 NFD로 저장한 한글 파일명을 NFC로 바꿔, 윈도우에서 자모가 분리되어 보이지 않게 합니다 | 드래그 앤 드롭, Finder 우클릭, 감시 폴더 |
| **윈도우용 압축** | NFC 파일명으로 압축하고 `.DS_Store`, `__MACOSX`를 뺍니다 | Finder 우클릭 |
| **Finder 확장** | 빈 곳·항목 우클릭에 새 텍스트 파일, 여기서 터미널 열기, 경로 복사(NFC)를 더합니다 | Finder 우클릭 |
| **백틱 고정** | 한글 입력 중에도 ₩ 키로 백틱(`` ` ``)을 입력합니다 | 설정에서 켜기 (기본 꺼짐) |

v2 이후에는 한/영 입력 상태 표시, 한/영 전환키 설정을 생각하고 있습니다.

### 한글 파일명 변환

세 가지 방법으로 쓸 수 있습니다.

- **드래그 앤 드롭**: 메뉴바 아이콘을 눌러 창을 열고 파일이나 폴더를 끌어다 놓습니다.
  창은 다른 앱을 클릭해도 닫히지 않습니다. 아이콘을 다시 누르거나 Esc로 닫습니다.
- **Finder 우클릭**: 파일이나 폴더를 우클릭하고 **파일명을 NFC로 바꾸기**를 고릅니다.
  Finder에서는 NFC와 NFD 이름이 똑같아 보이므로 결과는 알림으로 알려줍니다.
  이미 NFC 이름인 파일만 고르면 메뉴가 나오지 않습니다. 폴더는 안쪽을 확인할 수 없어 항상 나옵니다.
  처음 한 번은 Finder 확장을 켜야 합니다: Shims 설정 → 한글 파일명 변환 → **Finder 우클릭 메뉴: 켜기…**
  (또는 시스템 설정 → 일반 → 로그인 항목 및 확장 프로그램 → Finder)
- **감시 폴더**: Shims 설정에서 폴더를 추가하면 그 폴더(하위 포함)에 들어오는 NFD 이름을 자동으로 바꿉니다.
  추가할 때와 앱이 시작할 때 이미 있던 항목도 바꿉니다. 결과는 메뉴바 창에 표시하고,
  충돌·실패처럼 손봐야 하는 경우만 알림으로 알려줍니다.

동작:

- 폴더를 넣으면 하위 항목까지 바꿉니다 (설정에서 끌 수 있음)
- 이미 NFC인 이름은 건드리지 않습니다
- HFS+ 볼륨은 이름을 NFC로 바꿔도 NFD로 다시 저장합니다. 이런 경우 결과에 경고로 표시됩니다
- 같은 폴더에 NFC 이름의 다른 파일이 이미 있으면 덮어쓰지 않고 건너뜁니다

감시 폴더에서는 추가로:

- 크기와 수정 시간이 2초 동안 그대로일 때 바꿉니다 (쓰는 중인 파일을 건드리지 않음).
  폴더를 넣으면 한 단계씩 내려가며 안쪽 항목도 각각 기다리므로, 깊을수록 조금 더 걸립니다
- 숨김 파일, 다운로드 중인 임시 파일(`.crdownload`, `.part`, `.download`), 감시 폴더 자체의 이름,
  `.app` 같은 패키지의 안쪽(서명이 깨짐)은 건드리지 않습니다
- HFS+처럼 NFD로 되돌리는 볼륨에서는 같은 항목을 다시 처리하지 않습니다 (무한 반복 방지)
- iCloud Drive, Dropbox 같은 클라우드 동기화 폴더는 추가할 때 경고합니다.
  다른 기기가 NFD 이름으로 다시 올리면 변환과 동기화가 반복되거나 충돌 사본이 생길 수 있습니다

### 윈도우용 압축

Finder에서 파일이나 폴더를 고르고 우클릭 → **윈도우용으로 압축**을 누릅니다.
Finder의 "압축"과 달리 윈도우 탐색기에서 한글 이름이 깨지지 않는 zip을 만듭니다.

- 원본 옆에 zip을 만듭니다. 하나를 고르면 `보고서.zip`(파일이면 `보고서.pdf.zip`), 여러 개면 `Archive.zip`입니다.
  같은 이름이 있으면 `Archive 2.zip`처럼 번호를 붙이고 덮어쓰지 않습니다
- zip 안의 이름은 NFC로 넣고, 윈도우가 UTF-8로 읽도록 표시합니다. 원본 파일 이름은 바꾸지 않습니다
- `.DS_Store`, `._*`, `__MACOSX`와 확장 속성은 뺍니다. 그 밖의 숨김 파일(`.gitignore` 등)은 넣습니다
- 심볼릭 링크는 뺍니다
- 읽을 수 없는 파일이 하나라도 있으면 zip을 만들지 않습니다
- 압축하는 동안 메뉴바 창에 "압축 중"이 보이고, 끝나면 알림으로 알려줍니다

만든 zip의 이름을 Finder에서 한글로 바꾸면 macOS가 NFD로 저장할 수 있습니다.
메일 첨부 이름이 깨지면 그 zip을 우클릭 → **파일명을 NFC로 바꾸기**로 고치세요.

Finder 우클릭 메뉴는 한글 파일명 변환, 윈도우용 압축, Finder 확장 shim이 함께 씁니다. 하나라도 켜져 있으면 메뉴가 동작하고,
꺼진 shim의 메뉴는 보이지 않습니다. 모두 끄면 Finder 우클릭 메뉴 확장도 꺼집니다.

### Finder 확장

Finder 우클릭 메뉴에 세 가지를 더합니다. 설정에서 항목별로 켜고 끌 수 있습니다.

| 메뉴 | 빈 곳 우클릭 | 폴더 하나 우클릭 | 파일·여러 개 우클릭 |
| --- | --- | --- | --- |
| **새 텍스트 파일** | 지금 폴더에 | 그 폴더 안에 | - |
| **여기서 터미널 열기** | 지금 폴더에서 | 그 폴더에서 | - |
| **경로 복사** | 지금 폴더 경로 | 그 폴더 경로 | 고른 항목 경로들 |

- 새 텍스트 파일은 `새 텍스트 파일.txt`(이미 있으면 `새 텍스트 파일 2.txt`…)로 만들고 선택해 둡니다. Return을 눌러 이름을 바꾸세요
- 터미널은 기본 터미널 앱으로 엽니다
- 경로는 한 줄에 하나씩, 한글을 NFC로 바꿔 복사합니다. 윈도우 사용자에게 보내도 깨지지 않습니다

### 백틱 고정

macOS 한글 입력기는 `` ` `` 키를 누르면 `₩`를 입력합니다. 이 shim을 켜면
`~/Library/KeyBindings/DefaultKeyBinding.dict`에 아래 한 줄을 넣어 `` ` ``가 입력되게 합니다.
끄면 이 줄만 지웁니다. 파일이 이미 있으면 다른 내용은 그대로 두고, 처음 고칠 때
`DefaultKeyBinding.dict.shims-backup`으로 백업을 남깁니다.

```
	/* Shims: backtick */ "₩" = ("insertText:", "`");
```

- 기본으로 꺼져 있습니다. 설정에서 직접 켜세요
- **이미 열려 있는 앱은 다시 실행해야 적용됩니다** (켤 때도 끌 때도)
- **켜 둔 동안 ₩를 입력할 수 없습니다**
- macOS 기본 텍스트 입력을 쓰는 앱에만 적용됩니다. JetBrains 계열처럼 입력을 직접 처리하는 앱에서는 동작하지 않습니다

Shims를 켜 둔 채 지웠다면 `DefaultKeyBinding.dict`를 열어 `/* Shims: backtick */`이 있는 줄을 지우고
앱을 다시 실행하세요. 그 줄만 있던 파일이면 파일을 지워도 됩니다.

## 설치

[GitHub Releases](https://github.com/YunKul-Lee/shims-mac/releases)에서 `Shims-<버전>.zip`을 받아 풀고 `Shims.app`을 `/Applications`로 옮기세요.
바뀐 내용은 [CHANGELOG.md](CHANGELOG.md)에 있습니다.

Apple Developer Program 없이 ad-hoc 서명으로 배포하므로,
처음 실행할 때 Gatekeeper가 막습니다. 다음 중 한 가지 방법으로 여세요.

- **macOS 15 이상**: 앱을 한 번 열어 경고를 닫은 뒤, 시스템 설정 → 개인정보 보호 및 보안에서 아래로 스크롤해 **그래도 열기**를 누릅니다
- **macOS 14**: Finder에서 앱을 우클릭 → **열기**를 선택합니다
- **터미널** (버전 공통): 다음을 실행합니다

```sh
xattr -dr com.apple.quarantine /Applications/Shims.app
```

요구 사항: macOS 14 Sonoma 이상

## 빌드

필요한 것:

- Xcode (툴체인·SDK용. Command Line Tools만으로는 SwiftUI 매크로 플러그인이 없어 빌드되지 않습니다)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

```sh
git clone https://github.com/YunKul-Lee/shims-mac.git
cd shims-mac
xcodegen generate                       # project.yml → Shims.xcodeproj
xcodebuild -scheme Shims build          # 빌드
xcodebuild -scheme Shims test           # 테스트
```

`Shims.xcodeproj`는 생성물이라 커밋하지 않습니다. `project.yml`을 고친 뒤에는 `xcodegen generate`를 다시 실행하세요.

릴리스는 main 브랜치에서 `scripts/release.sh`로 합니다. 자세한 순서는 [docs/specs/release.md](docs/specs/release.md)에 있습니다.

### VS Code에서 개발하기

[SweetPad](https://sweetpad.hyzyla.dev/) 확장으로 VS Code에서 빌드·실행합니다.
자동 완성을 쓰려면 `brew install xcode-build-server`를 설치하고
명령 팔레트에서 **SweetPad: Generate Build Server Config**를 실행하세요 (`buildServer.json`은 커밋하지 않습니다).

## 구조

```
Sources/Shims/
├── App/            앱 진입점, AppDelegate(shim 등록, shims:// URL 수신)
├── Core/           Shim 프로토콜, ShimRegistry, 여러 shim이 함께 쓰는 로직
├── MenuBar/        메뉴바 창 (켜진 shim만 표시)
├── Settings/       설정 화면 (shim 목록과 토글)
└── Shims/<이름>/    shim별 코드
Sources/ShimsFinderSync/   Finder 우클릭 메뉴 확장 (샌드박스 안에서 동작, shims:// URL로 본체에 요청)
Sources/Shared/            본체와 확장이 함께 컴파일하는 코드
Tests/ShimsTests/          단위 테스트 (Swift Testing)
```

### 새 shim 추가하기

1. `Sources/Shims/Shims/<이름>/`에 `Shim` 프로토콜을 따르는 클래스를 만듭니다
   (`id`, `name`, `systemImage`, `summary`, `makeMenuView()`, `makeSettingsView()`).
   켜고 끌 때 할 일이 있으면 `activate()` / `deactivate()`를 구현합니다.
2. [`AppDelegate.swift`](Sources/Shims/App/AppDelegate.swift)의 `ShimRegistry(shims:)` 목록에 추가합니다.
3. 앱 확장(Finder 메뉴 등)에서 요청을 받으려면 `handle(_:)`을 구현합니다. `shims://<id>/<action>?path=…` 요청이 켜진 shim에만 전달됩니다.

`id`는 켜기/끄기 상태를 저장하는 키이므로 한 번 정하면 바꾸지 마세요.

### 한글 파일명을 다룰 때 주의할 점

- Swift의 `String ==`는 NFC와 NFD를 같은 문자열로 봅니다. NFC인지는 UTF-8 바이트로 비교해야 합니다
  (`UnicodeNormalization.isNFC`).
- `FileManager.createFile` / `createDirectory` / `moveItem`은 NFC 이름을 NFD로 바꿔 저장합니다.
  이름을 NFC 그대로 쓰려면 POSIX 함수(`open`, `mkdir`, `rename`)를 호출하세요.

## 참고한 도구

- [nfd2nfc](https://github.com/elgar328/nfd2nfc): Rust, 감시 기능 포함
- BandiNamer (반디소프트)
- [mac2win-zip](https://github.com/Wordbe/mac2win-zip)

## 라이선스

[MIT](LICENSE)
