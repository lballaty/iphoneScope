#!/bin/sh
# File: Config/stamp-build.sh
# Description: Captures source metadata and validates the bundled notes before stamping the built app.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Codex (iPhoneScope fleet lead)
# Created: 2026-12-20

set -eu

revision_file="$TARGET_TEMP_DIR/justscope-source-revision.txt"

# Scheme pre-action. Export a small input for the sandboxed build phase.
if [ "${1:-}" = capture-revision ]; then
    revision=
    if source_revision=$(git -C "$SRCROOT" rev-parse --short=12 HEAD 2>/dev/null) &&
       source_status=$(GIT_OPTIONAL_LOCKS=0 git -C "$SRCROOT" status --porcelain --untracked-files=normal 2>/dev/null); then
        revision="$source_revision"
        if [ -n "$source_status" ]; then
            revision="$revision-dirty"
        fi
    fi
    mkdir -p "$TARGET_TEMP_DIR"
    printf '%s\n' "$revision" > "$revision_file"
    exit 0
fi

plist="$TARGET_BUILD_DIR/$INFOPLIST_PATH"
notes="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/ReleaseNotes.plist"
buddy=/usr/libexec/PlistBuddy
version=$("$buddy" -c 'Print :CFBundleShortVersionString' "$plist")
build=$("$buddy" -c 'Print :CFBundleVersion' "$plist")

# The first entry is the release shown at the top of the in-app history.
if [ "$("$buddy" -c 'Print :0:version' "$notes" 2>/dev/null || true)" != "$version" ] ||
   [ "$("$buddy" -c 'Print :0:build' "$notes" 2>/dev/null || true)" != "$build" ] ||
   [ -z "$("$buddy" -c 'Print :0:changes:0' "$notes" 2>/dev/null || true)" ]; then
    printf 'error: Add release notes for justScope %s (%s) at the top of DigiScope/ReleaseNotes.plist.\n' "$version" "$build" >&2
    exit 1
fi

stamp=$(date -u '+%Y-%m-%d %H:%M UTC')
"$buddy" -c 'Delete :JustScopeBuildDate' "$plist" 2>/dev/null || true
"$buddy" -c "Add :JustScopeBuildDate string $stamp" "$plist"

"$buddy" -c 'Delete :JustScopeRevision' "$plist" 2>/dev/null || true
if [ -s "$revision_file" ] && read -r revision < "$revision_file" && [ -n "$revision" ]; then
    "$buddy" -c "Add :JustScopeRevision string $revision" "$plist"
fi

printf '%s\n' "$stamp" > "$DERIVED_FILE_DIR/build-date-stamp.txt"
printf 'justScope build date stamped: %s\n' "$stamp"
