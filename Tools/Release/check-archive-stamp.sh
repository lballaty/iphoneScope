#!/bin/zsh
# File: Tools/Release/check-archive-stamp.sh
# Description: Checks an Xcode archive (or the app inside one) before it is exported or uploaded (App Store Connect,
#              TestFlight, Developer ID): the app's Info.plist carries the build stamp that Config/stamp-build.sh
#              writes, JustScopeBuildDate ("YYYY-MM-DD HH:MM UTC") and JustScopeRevision (the source commit, never
#              "-dirty"), and the signature still holds (codesign --verify --deep --strict, so the stamp was written
#              before signing). The build 12 archive (2027-01-01) printed "justScope build date stamped" yet shipped
#              without both keys: the script sandbox let the stamp phase read the Info.plist but not write it.
#              Usage:  zsh Tools/Release/check-archive-stamp.sh <path.xcarchive | path/DigiScope.app> [--allow-dirty]
#              Exit 0 when every check passes, 1 when one fails, 2 on wrong usage. --self-test checks this script
#              on made-up apps (run by Tools/run-mac-checks.sh as ArchiveStamp).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 archive stamp)
# Created: 2027-01-01

buddy=/usr/libexec/PlistBuddy

check_app() { # app allow_dirty -> prints PASS/FAIL lines, returns 0 when all pass
  local app=$1 allow_dirty=$2 plist="$1/Info.plist" bad=0 date rev
  if [[ ! -f $plist ]]; then echo "FAIL no Info.plist in ${app:t}"; return 1; fi
  date=$("$buddy" -c 'Print :JustScopeBuildDate' "$plist" 2>/dev/null)
  rev=$("$buddy" -c 'Print :JustScopeRevision' "$plist" 2>/dev/null)
  if [[ $date =~ '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} UTC$' ]]; then echo "PASS JustScopeBuildDate = $date"
  else echo "FAIL JustScopeBuildDate ${date:+is '$date', not YYYY-MM-DD HH:MM UTC}${date:-missing}"; bad=1; fi
  if [[ $rev =~ '^[0-9a-f]{7,40}(-dirty)?$' ]]; then
    if [[ $rev == *-dirty && $allow_dirty != 1 ]]; then
      echo "FAIL JustScopeRevision = $rev: built with uncommitted changes (archive a clean checkout, or --allow-dirty for a local check)"; bad=1
    else echo "PASS JustScopeRevision = $rev"; fi
  else echo "FAIL JustScopeRevision ${rev:+is '$rev', not a commit}${rev:-missing}"; bad=1; fi
  local sig
  if sig=$(codesign --verify --deep --strict "$app" 2>&1); then echo "PASS codesign --verify --deep --strict"
  else echo "FAIL codesign --verify --deep --strict: ${sig//$'\n'/; }"; bad=1; fi
  return $bad
}

app_in() { # archive or app path -> the app path, or empty
  local p=${1%/}
  if [[ $p == *.app ]]; then print -r -- "$p"; return; fi
  local apps=("$p"/Products/Applications/*.app(N))
  [[ ${#apps} -eq 1 ]] && print -r -- "${apps[1]}"
}

self_test() {
  local dir fails=0 out
  dir=$(mktemp -d "${TMPDIR:-/tmp}/justscope-archive-stamp-XXXXXX") || return 1
  make_app() { # name date rev
    local app="$dir/$1.xcarchive/Products/Applications/DigiScope.app"
    mkdir -p "$app"
    printf '#!/bin/sh\n' > "$app/DigiScope"; chmod +x "$app/DigiScope"
    "$buddy" -c 'Add :CFBundleIdentifier string test.justscope.archivestamp' -c 'Add :CFBundleExecutable string DigiScope' \
             -c 'Add :CFBundlePackageType string APPL' "$app/Info.plist" > /dev/null
    [[ -n $2 ]] && "$buddy" -c "Add :JustScopeBuildDate string $2" "$app/Info.plist"
    [[ -n $3 ]] && "$buddy" -c "Add :JustScopeRevision string $3" "$app/Info.plist"
    codesign -s - --force "$app" > /dev/null 2>&1
    print -r -- "$dir/$1.xcarchive"
  }
  expect() { # label want(0|1) path [allow]
    check_app "$(app_in $3)" "${4:-0}" > /dev/null; local got=$?
    if [[ $got == $2 ]]; then echo "PASS self-test: $1"; else echo "FAIL self-test: $1 (exit $got, expected $2)"; fails=$((fails + 1)); fi
  }
  expect "stamped archive passes" 0 "$(make_app good '2027-01-01 22:01 UTC' 559f3b7a1b2c)"
  expect "archive without both keys fails (the build 12 archive)" 1 "$(make_app nokeys '' '')"
  expect "archive without the revision fails" 1 "$(make_app norev '2027-01-01 22:01 UTC' '')"
  expect "archive without the date fails" 1 "$(make_app nodate '' 559f3b7a1b2c)"
  expect "dirty revision fails" 1 "$(make_app dirty '2027-01-01 22:01 UTC' 559f3b7a1b2c-dirty)"
  expect "dirty revision passes with --allow-dirty" 0 "$dir/dirty.xcarchive" 1
  local changed; changed=$(make_app resigned '2027-01-01 22:01 UTC' 559f3b7a1b2c)
  "$buddy" -c 'Set :JustScopeBuildDate 2027-01-02 00:00 UTC' "$(app_in $changed)/Info.plist"
  expect "stamp written after signing fails" 1 "$changed"
  expect "the app path itself works" 0 "$dir/good.xcarchive/Products/Applications/DigiScope.app"
  echo "self-test: $fails failed (scratch $dir)"
  [[ $fails -eq 0 ]]
}

if [[ $1 == --self-test ]]; then self_test; exit $?; fi
target=$1; allow=0
[[ $2 == --allow-dirty ]] && allow=1
if [[ -z $target || ! -e $target ]]; then
  echo "usage: zsh Tools/Release/check-archive-stamp.sh <path.xcarchive | path/DigiScope.app> [--allow-dirty]" >&2; exit 2
fi
app=$(app_in "$target")
if [[ -z $app ]]; then echo "FAIL no single app under $target/Products/Applications"; exit 1; fi
echo "Checking ${app}"
if check_app "$app" $allow; then echo "Archive stamp: PASS"; exit 0; fi
echo "Archive stamp: FAIL - do not export or upload this archive"; exit 1
