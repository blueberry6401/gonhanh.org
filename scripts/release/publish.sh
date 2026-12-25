#!/bin/bash
# Test, build, and publish a release of the fork. The installed app then offers it as an update.
#
# Versions are <upstream version>.<n>: 1.0.165.1, 1.0.165.2, then 1.0.166.1 after merging v1.0.166.
# Tags have no "v" prefix on purpose: "v*" tags are upstream's and trigger the CI release workflow.
#
# Needs in the login keychain, once per Mac:
#   - a "Developer ID Application" certificate of $TEAM with its private key
#   - an App Store Connect API key for notarization, saved with:
#     xcrun notarytool store-credentials gonhanh-notary --key <.p8> --key-id <id> --issuer <id>
set -euo pipefail

REPO="blueberry6401/gonhanh.org"
REMOTE="fork"
APP_NAME="GoNhanh"

cd "$(dirname "$0")/../.."
APP="platforms/macos/build/Release/$APP_NAME.app"
PRODUCT="platforms/macos/build/DerivedData/Build/Products/Release/$APP_NAME.app"
DMG="platforms/macos/build/$APP_NAME.dmg"
INSTALLED="/Applications/$APP_NAME.app"
# The app refuses updates that don't match this. Keep in sync with UpdateManager.signingRequirement.
TEAM="H4JK8K8Y6S"
REQUIREMENT="anchor apple generic and identifier \"org.gonhanh.GoNhanh\" and certificate leaf[subject.OU] = \"$TEAM\""
NOTARY_PROFILE="gonhanh-notary"

fail() { echo "❌ $*" >&2; exit 1; }

# Apple's malware scan. Without it Gatekeeper blocks the app on every Mac that downloads it.
notarize() {
    local out id
    out=$(xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait --timeout 30m 2>&1) || true
    if [[ "$out" != *"status: Accepted"* ]]; then
        echo "$out" >&2
        id=$(sed -n 's/^ *id: //p' <<<"$out" | head -1)
        [ -z "$id" ] || xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" >&2 || true
        fail "Apple did not notarize $1"
    fi
}

next_version() {
    local base last
    base=$(git describe --tags --abbrev=0 --match 'v*' --exclude '*-*')
    base=${base#v}
    # Ask GitHub, not local tags, so a release made on another machine is never reused
    last=$(git ls-remote --tags --refs "$REMOTE" "refs/tags/$base.*" |
        sed 's|.*refs/tags/||' | awk -F. 'NF==4 && $4 ~ /^[0-9]+$/ {print $4}' | sort -n | tail -1)
    echo "$base.$((${last:-0} + 1))"
}

if [ "${1:-}" = "--next-version" ]; then
    next_version
    exit
fi

[ "$(git branch --show-current)" = "main" ] || fail "Only publish from main"
git diff --quiet HEAD || fail "Uncommitted changes: commit them first"
gh auth status >/dev/null 2>&1 || fail "gh is not logged in"
IDENTITY=$(security find-identity -v -p codesigning | sed -n "s/.*\"\(Developer ID Application: .*($TEAM)\)\"/\1/p" | head -1)
[ -n "$IDENTITY" ] || fail "No Developer ID Application certificate of team $TEAM in the keychain"
xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 ||
    fail "Can't reach Apple's notary service with the keychain profile $NOTARY_PROFILE"
git fetch -q "$REMOTE" main
git merge-base --is-ancestor "$REMOTE/main" HEAD || fail "$REMOTE/main has commits you don't have: merge them first"

VERSION=$(next_version)
SHA=$(git rev-parse HEAD)
echo "🚀 Publishing $VERSION"

echo "→ Testing and building"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
(cd core && cargo test --quiet) >"$WORK/test.log" 2>&1 &
TESTS=$!
rm -rf "$APP" "$PRODUCT" # never package a stale app if xcodebuild fails
./scripts/build/core.sh
GONHANH_KEEP_RUNNING=1 GONHANH_SIGN_IDENTITY="$IDENTITY" ./scripts/build/macos.sh --version "$VERSION"
wait "$TESTS" || { cat "$WORK/test.log"; fail "Tests failed"; }

BUILT=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
[ "$BUILT" = "$VERSION" ] || fail "Built app says $BUILT, expected $VERSION"

# macos.sh signs for development (debuggable). Re-sign for release.
codesign --force --deep --sign "$IDENTITY" --options runtime --timestamp \
    --entitlements platforms/macos/GoNhanh.entitlements.production "$APP"
codesign --verify --deep --strict -R="$REQUIREMENT" "$APP" || fail "App would be refused as an update"

echo "→ Notarizing (Apple usually takes a few minutes)"
ditto -c -k --keepParent "$APP" "$WORK/$APP_NAME.zip"
notarize "$WORK/$APP_NAME.zip"
xcrun stapler staple -q "$APP" # lets the app open for the first time without internet

echo "→ Packaging"
STAGING="$WORK/dmg"
mkdir "$STAGING"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -quiet -ov -srcfolder "$STAGING" -volname "$APP_NAME" -format UDZO "$DMG"
codesign --sign "$IDENTITY" --timestamp "$DMG"
notarize "$DMG"
xcrun stapler staple -q "$DMG"

# Same checks Gatekeeper makes on a Mac that downloads the release
spctl --assess --type open --context context:primary-signature "$DMG" || fail "Gatekeeper rejects the DMG"
spctl --assess --type execute "$APP" || fail "Gatekeeper rejects the app"

echo "→ Releasing"
PREVIOUS=$(git describe --tags --abbrev=0 --exclude '*-*' HEAD)
NOTES=$(git log --no-merges --invert-grep --grep='update contributors' --format='- %s' "$PREVIOUS..HEAD")
git push "$REMOTE" "$SHA:refs/heads/main"
gh release create "$VERSION" "$DMG" --repo "$REPO" --target "$SHA" \
    --title "$VERSION" --notes "${NOTES:-- Build lại}" --latest
git fetch -q "$REMOTE" "refs/tags/$VERSION:refs/tags/$VERSION"

# The app checks for updates at launch, so restart it to offer the new version right away.
# GitHub serves the public list from a ~60s cache: wait until the exact request the app makes shows
# the release. 10s apart, as anonymous calls are limited to 60 an hour.
echo "→ Waiting for GitHub to list the release"
for _ in $(seq 1 12); do
    LIST=$(curl -fsS -H 'Accept: application/vnd.github.v3+json' "https://api.github.com/repos/$REPO/releases" || true)
    [[ "$LIST" == *"\"$VERSION\""* ]] && break
    sleep 10
done
if [ -d "$INSTALLED" ]; then
    killall "$APP_NAME" 2>/dev/null || true
    sleep 1
    open "$INSTALLED"
fi

echo "✅ $VERSION: https://github.com/$REPO/releases/tag/$VERSION"
