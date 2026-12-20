#!/usr/bin/env bash
# Records raw footage for the Mac App Store app preview (App Review Guideline
# 2.3.4: previews must be screen captures of the app itself).
#
# Builds the Release app and resets it to first launch; opens a demo article in
# Safari (copying from its "Copy link" button avoids Safari's Favorites and
# Reading List popover) and a fresh 28 pt TextEdit document side by side; waits
# for the welcome window, then records the top 16:9 band of the main display
# (menu bar included) for 40 seconds. Other apps are hidden while it records. Spoken cues walk you through the shots,
# so it works when run from Claude Code with `!`. The recording is silent.
#
# Output: build/preview/raw.mov. Then run make-preview.sh.
# Needs Screen Recording permission for your terminal and Automation
# permission for it to control Safari and TextEdit.
set -euo pipefail
cd "$(dirname "$0")/../.."
here=Tools/Preview
out=build/preview
mkdir -p "$out"

echo "Building Link Stripper (Release)…"
xcodebuild -scheme LinkStripper -configuration Release -derivedDataPath "$out/dd" \
  -allowProvisioningUpdates build > "$out/build.log" 2>&1 || { echo "Build failed: $out/build.log"; exit 1; }
app="$PWD/$out/dd/Build/Products/Release/Link Stripper.app"

# Quit any running copy and make the next launch a first launch.
pkill -f "Link Stripper.app/Contents/MacOS/Link Stripper" 2>/dev/null || true
prefs="$HOME/Library/Containers/com.silkyapps.linkstripper/Data/Library/Preferences/com.silkyapps.linkstripper"
defaults write "$prefs" welcomeShown -bool false
defaults write "$prefs" enabled -bool true
defaults write "$prefs" notificationsEnabled -bool false

# Serve the demo article from localhost, so Safari's address bar shows no file path.
python3 -m http.server 8777 --bind 127.0.0.1 --directory "$here" > "$out/http.log" 2>&1 &
server=$!
trap 'kill $server 2>/dev/null || true' EXIT
sleep 1

# Main display size in points; record a 16:9 band from the top.
read -r w h < <(osascript -l JavaScript -e 'ObjC.import("AppKit"); const f = $.NSScreen.mainScreen.frame; `${f.size.width} ${f.size.height}`')
w=${w%.*}; bh=$(( w * 9 / 16 )); mid=$(( w / 2 ))

# A fresh, empty 28 pt document each time (TextEdit autosaves pastes into it).
doc="$PWD/$out/Shared links.rtf"
osascript -e 'tell application "TextEdit" to close (documents whose name is "Shared links.rtf") saving no' 2>/dev/null || true
printf '{\\rtf1\\ansi{\\fonttbl\\f0\\fswiss Helvetica;}\\f0\\fs56 \n}' > "$doc"
# Close leftover demo windows from earlier takes.
osascript -e 'tell application "Safari" to close (every window whose URL of current tab starts with "http://localhost:8777" or URL of current tab starts with "https://example.com")' 2>/dev/null || true
osascript <<OSA
tell application "TextEdit"
  open POSIX file "$doc"
  delay 1
  set bounds of front window to {$((mid + 10)), 60, $((w - 24)), $((bh - 12))}
  activate
end tell
tell application "Safari"
  make new document with properties {URL:"http://localhost:8777/demo-article.html"}
  delay 1.5
  set bounds of front window to {24, 60, $((mid - 10)), $((bh - 12))}
  activate
end tell
OSA

# Launch and wait for the welcome window, so the recording starts on it.
open "$app"
for _ in $(seq 1 60); do
  n=$(osascript -l JavaScript -e 'ObjC.import("CoreGraphics"); ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly, 0))).filter(w => w.kCGWindowOwnerName === "Link Stripper" && w.kCGWindowLayer === 0).length')
  [ "$n" -gt 0 ] && break
  sleep 0.5
done
sleep 1

# Hide every other app (your terminal included) so only Safari, TextEdit and
# Link Stripper are on screen; they come back when recording ends.
# NSRunningApplication.hide needs no Accessibility permission.
hidden=$(osascript -l JavaScript <<'JXA'
ObjC.import("AppKit");
const keep = ["com.apple.Safari", "com.apple.TextEdit", "com.silkyapps.linkstripper", "com.apple.finder"];
const all = $.NSWorkspace.sharedWorkspace.runningApplications;
const hid = [];
for (let i = 0; i < all.count; i++) {
  const a = all.objectAtIndex(i);
  if (Number(a.activationPolicy) !== 0 || a.hidden) continue;
  const id = ObjC.unwrap(a.bundleIdentifier) || "";
  if (keep.includes(id)) continue;
  a.hide; hid.push(id);
}
hid.join(" ");
JXA
)
osascript -e 'tell application "Safari" to activate'
sleep 1.5

say "Recording" &
screencapture -v -k -V 40 -R0,0,"$w","$bh" "$out/raw.mov" &
rec=$!
( sleep 1;  say "Click Done"
  sleep 5;  say "In Safari, click Copy link"
  sleep 7;  say "Click in TextEdit, then press command V"
  sleep 8;  say "Click the banana in the menu bar"
  sleep 9;  say "Press escape"
  sleep 6;  say "Finished" ) &
cues=$!
wait $rec
wait $cues 2>/dev/null || true
# Bring back the apps that were hidden.
for id in $hidden; do
  osascript -l JavaScript -e "ObjC.import('AppKit'); const a = \$.NSRunningApplication.runningApplicationsWithBundleIdentifier('$id'); for (let i = 0; i < a.count; i++) a.objectAtIndex(i).unhide; ''" >/dev/null 2>&1 || true
done
echo "Saved $out/raw.mov. Next: Tools/Preview/make-preview.sh START END"
