#!/usr/bin/env bash
# =============================================================================
# dock_cleanup.sh
# Rebuilds the macOS Dock to a clean troubleshooting layout.
#
# No admin/sudo required — operates on the current user's Dock plist only.
# Safe to re-run (clears and rebuilds from scratch each time).
#
# Dock order (L → R):
#   Finder · Apps (macOS 26) / Applications folder · Safari · Notes ·
#   Company Portal · Terminal · Privileges ·
#   Microsoft AutoUpdate · System Settings / System Preferences
# =============================================================================

set -uo pipefail

PLIST="$HOME/Library/Preferences/com.apple.dock.plist"
PB="/usr/libexec/PlistBuddy"
APP_INDEX=0   # tracks current position in persistent-apps array

# ── Helper: append one app tile to persistent-apps ───────────────────────────
add_app() {
    local label="$1"
    local path="$2"

    if [[ ! -e "$path" ]]; then
        printf '  [SKIP] Not found: %s\n' "$path"
        return 0
    fi

    "$PB" -c "Add :persistent-apps:${APP_INDEX} dict"                                              "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data dict"                                    "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:file-label string ${label}"              "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:file-data dict"                          "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:file-data:_CFURLString string ${path}"   "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:file-data:_CFURLStringType integer 0"    "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-type string file-tile"                        "$PLIST"

    APP_INDEX=$((APP_INDEX + 1))
    printf '  [OK]   %s\n' "$label"
}

# ── Helper: append a directory/folder tile to persistent-apps (left side) ────
add_folder() {
    local label="$1"
    local path="$2"

    if [[ ! -e "$path" ]]; then
        printf '  [SKIP] Not found: %s\n' "$path"
        return 0
    fi

    "$PB" -c "Add :persistent-apps:${APP_INDEX} dict"                                              "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data dict"                                    "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:file-label string ${label}"              "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:file-data dict"                          "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:file-data:_CFURLString string ${path}"   "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:file-data:_CFURLStringType integer 0"    "$PLIST"
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:arrangement integer 1"                   "$PLIST"  # sort by name
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:displayas integer 1"                     "$PLIST"  # display as folder icon
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-data:showas integer 2"                        "$PLIST"  # open as grid
    "$PB" -c "Add :persistent-apps:${APP_INDEX}:tile-type string directory-tile"                   "$PLIST"

    APP_INDEX=$((APP_INDEX + 1))
    printf '  [OK]   %s (folder)\n' "$label"
}

# ── 1. Detect macOS version → correct Settings app name and path ──────────────
OS_MAJOR=$(sw_vers -productVersion | cut -d. -f1)
if [[ "$OS_MAJOR" -ge 13 ]]; then
    SETTINGS_LABEL="System Settings"
    SETTINGS_PATH="/System/Applications/System Settings.app"
else
    SETTINGS_LABEL="System Preferences"
    SETTINGS_PATH="/System/Applications/System Preferences.app"
fi

# ── 2. Locate Microsoft AutoUpdate (two common MDM deployment paths) ──────────
MAU_PATH=""
for candidate in \
    "/Library/Application Support/Microsoft/MAU2.0/Microsoft AutoUpdate.app" \
    "/Applications/Microsoft AutoUpdate.app"; do
    if [[ -e "$candidate" ]]; then
        MAU_PATH="$candidate"
        break
    fi
done

# ── 3. Clear all existing Dock items ─────────────────────────────────────────
printf '\n==> Clearing existing Dock items...\n'
defaults delete com.apple.dock persistent-apps   2>/dev/null || true
defaults delete com.apple.dock persistent-others 2>/dev/null || true

# Initialise empty arrays in the plist for PlistBuddy to populate
"$PB" -c "Add :persistent-apps array"   "$PLIST" 2>/dev/null || true
"$PB" -c "Add :persistent-others array" "$PLIST" 2>/dev/null || true

# ── 4. Add apps in L → R order ───────────────────────────────────────────────
printf '==> Adding apps...\n'
add_app "Finder" "/System/Library/CoreServices/Finder.app"

# macOS 26 Tahoe: dedicated Apps browsing view replaces Launchpad/folder stack
# Older macOS: fall back to /Applications as a left-side folder stack
if [[ "$OS_MAJOR" -ge 26 ]] && [[ -e "/System/Applications/Apps.app" ]]; then
    add_app "Apps" "/System/Applications/Apps.app"
else
    add_folder "Applications" "/Applications"
fi

add_app "Safari"         "/Applications/Safari.app"
add_app "Notes"          "/Applications/Notes.app"
add_app "Company Portal" "/Applications/Company Portal.app"  # adjust if your MDM installs it elsewhere
add_app "Terminal"       "/System/Applications/Utilities/Terminal.app"
add_app "Privileges"     "/Applications/Privileges.app"

if [[ -n "$MAU_PATH" ]]; then
    add_app "Microsoft AutoUpdate" "$MAU_PATH"
else
    printf '  [SKIP] Microsoft AutoUpdate not found in known paths\n'
fi

add_app "$SETTINGS_LABEL" "$SETTINGS_PATH"

# ── 5. Disable the recent apps section ───────────────────────────────────────
printf '==> Disabling recent apps section...\n'
defaults write com.apple.dock show-recents -bool false

# ── 6. Restart the Dock to apply all changes ─────────────────────────────────
printf '==> Restarting Dock...\n'
killall Dock

printf '\nDone. Dock rebuilt successfully.\n\n'
