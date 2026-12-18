#!/usr/bin/env bash
# Shims 릴리스: 테스트 → Release 빌드 → zip → (확인 후) 태그·GitHub 릴리스.
# 버전은 project.yml에서 읽는다. 버전 올리기와 CHANGELOG 정리는 먼저 커밋해 둔다.
# 자세한 순서: docs/specs/release.md
#
# RELEASE_NOTES_ONLY=<버전> 으로 실행하면 CHANGELOG에서 그 버전 절 본문만 출력하고 끝낸다.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

fail() {
    echo "릴리스 중단: $1" >&2
    exit 1
}

# CHANGELOG.md에서 `## [<버전>]` 제목 다음 줄부터 다음 `## [` 줄 직전까지 출력한다.
release_notes() {
    awk -v heading="## [$1]" '
        index($0, heading) == 1 { found = 1; next }
        found && /^## \[/ { exit }
        found { print }
    ' CHANGELOG.md
}

if [[ -n "${RELEASE_NOTES_ONLY:-}" ]]; then
    release_notes "$RELEASE_NOTES_ONLY"
    exit 0
fi

read_setting() {
    sed -n "s/^ *$1: *\"\\{0,1\\}\\([^\"]*\\)\"\\{0,1\\} *$/\\1/p" project.yml | head -n 1
}

version="$(read_setting MARKETING_VERSION)"
build="$(read_setting CURRENT_PROJECT_VERSION)"
tag="v$version"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "project.yml의 MARKETING_VERSION을 읽지 못했습니다 ($version)"
[[ "$build" =~ ^[0-9]+$ ]] || fail "project.yml의 CURRENT_PROJECT_VERSION을 읽지 못했습니다 ($build)"

# 사전 조건
# gh 문제로 릴리스가 태그만 남기고 멈추지 않도록, 테스트·빌드 전에 먼저 확인한다.
command -v gh >/dev/null || fail "gh(GitHub CLI)가 없습니다. brew install gh"
gh auth status >/dev/null 2>&1 || fail "gh에 로그인하지 않았습니다. gh auth login"
branch="$(git branch --show-current)"
[[ "$branch" == "main" ]] || fail "main 브랜치에서만 릴리스합니다 (지금: ${branch:-detached HEAD})"
[[ -z "$(git status --porcelain)" ]] || fail "커밋하지 않은 변경이 있습니다"
git fetch --quiet origin main --tags
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "origin/main과 다릅니다. 푸시하거나 받아 오세요"
if git rev-parse -q --verify "refs/tags/$tag" >/dev/null || [[ -n "$(git ls-remote --tags origin "refs/tags/$tag")" ]]; then
    fail "태그 ${tag}이 이미 있습니다"
fi
grep -q "^## \[$version\]" CHANGELOG.md || fail "CHANGELOG.md에 [$version] 절이 없습니다"

out="build/release"
derived="$out/DerivedData"
app="$derived/Build/Products/Release/Shims.app"
zip="$out/Shims-$version.zip"
notes="$out/notes-$version.md"
mkdir -p "$out"

echo "==> Shims $version ($build) 릴리스 준비"
echo "==> 테스트"
xcodegen generate >/dev/null
xcodebuild -scheme Shims test -quiet

echo "==> Release 빌드"
rm -rf "$derived"
xcodebuild -scheme Shims -configuration Release -derivedDataPath "$derived" build -quiet

built_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
[[ "$built_version" == "$version" ]] || fail "빌드한 앱의 버전이 $built_version 입니다 (기대: $version)"

echo "==> zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
release_notes "$version" > "$notes"

echo
echo "버전:  $version (빌드 $build)"
echo "커밋:  $(git rev-parse --short HEAD) $(git log -1 --format=%s)"
echo "zip:   $zip ($(du -h "$zip" | cut -f1))"
echo "노트:  $notes"
echo
read -r -p "태그 ${tag}을 푸시하고 GitHub 릴리스를 만들까요? [y/N] " answer
if [[ "$answer" != "y" ]]; then
    echo "zip만 만들었습니다: $zip"
    exit 0
fi

git tag -a "$tag" -m "Shims $version"
if ! git push origin "$tag"; then
    echo "태그를 푸시하지 못했습니다. 다시 실행하려면 로컬 태그를 지우세요: git tag -d $tag" >&2
    exit 1
fi
if ! gh release create "$tag" "$zip" --title "Shims $version" --notes-file "$notes"; then
    cat >&2 <<EOM
태그 ${tag}은 푸시했지만 GitHub 릴리스를 만들지 못했습니다. 둘 중 하나를 하세요.
  이어서 만들기: gh release create $tag $zip --title "Shims $version" --notes-file $notes
  되돌리기:     git push --delete origin $tag && git tag -d $tag
EOM
    exit 1
fi
echo "릴리스를 만들었습니다: $tag"
