#!/usr/bin/env bash
# Everything a release of Vzor Tizen needs, on a Mac.
#   tool/release.sh check                     every test and the analyzer
#   tool/release.sh prepare 1.0.7             the version, its commit, the builds, the tests, the signature
#   tool/release.sh publish 1.0.7 notes.md    main, the release with its four files, the links
# prepare changes nothing outside this folder. publish is seen by everyone.
# TIZEN_DEV: the folder with flutter-tizen, tizen-studio, dotnet and dotnet10 (~/tizen-dev).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
REPO=rustamPy/Vzor-Samsung-TV
DEV="${TIZEN_DEV:-$HOME/tizen-dev}"
LOGS="$ROOT/installer/out/logs"
FLUTTER="$DEV/flutter-tizen/flutter/bin/flutter"
DOTNET="${DOTNET:-$DEV/dotnet10/dotnet}"
export DOTNET DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
export PATH="$DEV/tizen-studio/tools:$DEV/tizen-studio/tools/ide/bin:$DEV/dotnet:$DEV/flutter-tizen/bin:$PATH"
VERSIONED=(app/pubspec.yaml app/tizen/tizen-manifest.xml installer/VzorInstaller.csproj installer/app.manifest)

die() { echo "STOP: $*" >&2; exit 1; }

# What a build rewrites by itself; never to commit.
changed() {
  git status --porcelain -- app installer tool brand .claude README.md CONTRIBUTING.md install.sh install.ps1 \
    | grep -vE 'app/analysis_options\.yaml|GeneratedPluginRegistrant|app/ios/Flutter/ephemeral/|app/linux/flutter/generated_plugin' || true
}

check() {
  mkdir -p "$LOGS"
  local bad=0
  (cd app && "$FLUTTER" test --no-pub -r expanded > "$LOGS/test.log" 2>&1) & local t=$!
  (cd app && "$FLUTTER" analyze --no-pub > "$LOGS/analyze.log" 2>&1) & local a=$!
  wait $t || true
  wait $a || true
  # analyze also ends with an error over mere hints, so its lines are counted, once it has really run.
  grep -qE 'issues? found|No issues' "$LOGS/analyze.log" || die "the analyzer did not finish: $LOGS/analyze.log"
  if grep -E '^ *(error|warning) ' "$LOGS/analyze.log"; then bad=1; fi
  grep -qE 'All tests passed|Some tests failed' "$LOGS/test.log" || die "the tests did not finish: $LOGS/test.log"
  # parser_test and compat_test need saved pages of the site that are not in the repository.
  if grep -F '[E]' "$LOGS/test.log" | grep -vE '(parser|compat)_test\.dart'; then bad=1; fi
  grep -oE '\+[0-9]+( ~[0-9]+)?( -[0-9]+)?:' "$LOGS/test.log" | tail -1
  [ $bad = 0 ] || die "new failures, see $LOGS"
  echo "checks passed"
}

bump() {
  python3 - "$1" <<'P'
import re, sys
v = sys.argv[1]
def put(path, pattern, new):
    s = open(path, encoding='utf-8', newline='').read()
    t, n = re.subn(pattern, new, s, count=1, flags=re.M)
    assert n == 1, path
    if t != s: open(path, 'w', encoding='utf-8', newline='').write(t)
old, build = re.search(r'^version: ([\d.]+)\+(\d+)', open('app/pubspec.yaml', encoding='utf-8').read(), re.M).groups()
if old != v:
    key = lambda x: [int(n) for n in x.split('.')]
    assert key(v) > key(old), f'{v} is not newer than {old}'
    put('app/pubspec.yaml', r'^version: .*$', f'version: {v}+{int(build) + 1}')
put('app/tizen/tizen-manifest.xml', r'(<manifest [^>]*?\bversion=")[^"]*', rf'\g<1>{v}')
put('installer/VzorInstaller.csproj', r'<Version>[^<]*', f'<Version>{v}')
put('installer/app.manifest', r'(<assemblyIdentity version=")[^"]*', rf'\g<1>{v}.0')
P
}

prepare() {
  local v=$1 tpk="installer/out/Vzor-Tizen-TV-$1.tpk"
  [ -z "$(changed)" ] || { changed; die "commit or put away these first"; }
  git fetch -q origin
  [ "$(git rev-list --count HEAD..origin/main)" = 0 ] || die "origin/main has commits that are not here"
  rm -f "installer/out/ready"
  bump "$v"
  git add "${VERSIONED[@]}"
  git diff --cached --quiet || git commit -q -m "Vzor Tizen $v"
  mkdir -p "$LOGS"
  ./installer/build.sh > "$LOGS/installers.log" 2>&1 & local i=$!
  (cd app && flutter-tizen build tpk --device-profile tv --release > "$LOGS/tpk.log" 2>&1) || die "the .tpk: $LOGS/tpk.log"
  wait $i || die "the installers: $LOGS/installers.log"
  echo "built"
  check
  # Only so that the file has a signature: the installer signs it again for the TV it goes to.
  "$DOTNET" run --project tool/sign -v quiet -- "app/build/tizen/tpk/com.rustampy.vzor-tizen-$v.tpk" "$tpk" "$DEV/vzor-release-cert" \
    > "$LOGS/sign.log" 2>&1 || die "the signature: $LOGS/sign.log"
  chmod 644 "$tpk"
  unzip -p "$tpk" tizen-manifest.xml | grep -q "version=\"$v\"" || die "another version in the .tpk"
  [ "$(unzip -l "$tpk" | grep -c 'signature.*\.xml')" = 2 ] || die "the .tpk is not signed"
  python3 -c "import sys; sys.exit(sys.argv[1].encode('utf-16le') not in open('installer/out/Vzor-Tizen-windows.exe','rb').read())" "$v" \
    || die "another version in the Windows installer"
  echo "$v $(git rev-parse HEAD)" > installer/out/ready
  echo "ready: $v. Nothing is published yet."
}

publish() {
  local v=$1 notes files sha main
  notes=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
  sha=$(git rev-parse HEAD)
  [ -s "$notes" ] || die "no notes in $notes"
  [ "$(cat installer/out/ready 2>/dev/null)" = "$v $sha" ] || die "run: tool/release.sh prepare $v (the code changed since, or it never ended well)"
  [ -z "$(changed)" ] || { changed; die "not in the builds: these changes"; }
  # A file of a release is never replaced: GitHub's link then leads to nothing for minutes.
  if gh release view "v$v" -R "$REPO" >/dev/null 2>&1; then die "v$v is on GitHub already"; fi
  git fetch -q origin
  git merge-base --is-ancestor origin/main HEAD || die "origin/main has commits that are not here"
  git push -q origin HEAD:main
  echo "main: $(git rev-parse --short HEAD). Uploading about 160 MB, it can take several minutes"
  files=("Vzor-Tizen-TV-$v.tpk" Vzor-Tizen-mac-apple.dmg Vzor-Tizen-mac-intel.dmg Vzor-Tizen-windows.exe)
  cd installer/out
  gh release create "v$v" -R "$REPO" --draft --target "$sha" --title "Vzor Tizen $v" --notes-file "$notes" "${files[@]}"
  cmp <(gh release view "v$v" -R "$REPO" --json assets --jq '.assets[]|"\(.digest|sub("sha256:";""))  \(.name)"' | sort) \
    <(shasum -a 256 "${files[@]}" | sort) || die "a file arrived broken; v$v is still a draft"
  gh release edit "v$v" -R "$REPO" --draft=false --latest
  for f in "${files[@]}"; do
    [ "$(curl -sIL -o /dev/null -w '%{http_code}' "https://github.com/$REPO/releases/latest/download/$f")" = 200 ] || die "no download: $f"
    echo "downloads: $f"
  done
  # The main folder (open in VS Code) follows, when it is on main and has no changes of its own in the way.
  main=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
  git fetch -q origin
  if [ "$(git -C "$main" branch --show-current)" = main ] && git -C "$main" merge -q --ff-only origin/main; then
    echo "updated: $main"
  else
    echo "NOT updated: $main"
  fi
  echo "published: https://github.com/$REPO/releases/tag/v$v"
}

version() { [[ "${1:-}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "a version like 1.0.7"; }
case "${1:-}" in
  check) check ;;
  prepare) version "${2:-}"; prepare "$2" ;;
  publish) version "${2:-}"; [ -n "${3:-}" ] || die "the notes file is missing"; publish "$2" "$3" ;;
  *) sed -n '2,8p' "$ROOT/tool/release.sh"; exit 2 ;;
esac
