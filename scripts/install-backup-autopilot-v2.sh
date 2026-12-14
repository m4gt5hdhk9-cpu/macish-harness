#!/bin/bash
# install-backup-autopilot-v2.sh  (v2 = v1 + dangling-symlink check, installs v9.1; written 2026-12-13; NOT yet reviewed by a different thread; NOT tested on a real Mac)
# Sets up the weekly-backup LaunchAgent for make-mainvault-backup-v9.1.sh. It touches ONLY these new things in YOUR home folder:
#   <home>/Library/Application Support/MainVault-backup/make-mainvault-backup-v9.1.sh   (a copy of the script, checked against a hash)
#   <home>/Library/LaunchAgents/com.local.mainvault-backup.plist                   (the schedule)
#   <home>/Library/Logs/MainVault-backup/                                          (an empty folder for the job's log)
# It never edits, moves or deletes anything that exists. If any of those already exists it STOPS and changes nothing.
# It does not read your notes, does not run the backup, and prints yes/no and counts only.
#
# How to run:  bash <drag this file> <drag make-mainvault-backup-v9.1.sh> <drag ~/MainVault> <drag CloudSync Drive/Vault backups>
# Last two lines must be "RESULT: ..." then "END". Anything else (or no END): it failed; tell me the last "Step N of 6" line.
# Exit codes: 0 installed. 1 refused or failed before changing anything. 2 failed after starting (see the lines printed).
echo "START install-backup-autopilot v1 (6 steps)"
export LC_ALL=C
exec 2>/dev/null
EXPECT_SHA="35b8c31dee6661e3""acf0a404a22a69db""b81b79af2d654d1e""157f5044b04dd694"
LABEL_ID="com.local.mainvault-backup"
fail() { echo "RESULT: STOPPED. $1"; echo "END"; exit "${2:-1}"; }

echo "Step 1 of 6: checking the arguments"
[ "$(uname)" = "Darwin" ] || fail "This is for a Mac."
S_IN="$1"; SRC_IN="$2"; DEST_IN="$3"
[ -n "$S_IN" ] && [ -n "$SRC_IN" ] && [ -n "$DEST_IN" ] || fail "Need three things: the v9.1 script, MainVault, then Vault backups."
[ -f "$S_IN" ] || fail "First argument is not a file."
[ -d "$SRC_IN" ] || fail "Second argument is not a folder."
[ -d "$DEST_IN" ] || fail "Third argument is not a folder."
SRC="$(cd "$SRC_IN" && pwd -P)" || fail "Cannot open the MainVault folder."
DEST="$(cd "$DEST_IN" && pwd -P)" || fail "Cannot open the Vault backups folder."
[ "${SRC##*/}" = "MainVault" ] || fail "The second folder is not named MainVault (wrong order?)."
[ "${DEST##*/}" = "Vault backups" ] || fail "The third folder is not named Vault backups (wrong order?)."
[ -d "$SRC/.notesapp" ] || fail "MainVault has no .notesapp folder, so it does not look like a vault."
case "$DEST/" in "$SRC"/*) fail "Vault backups is inside MainVault." ;; esac
case "$SRC$DEST" in *'&'*|*'<'*|*'>'*|*'"'*|*"'"*) fail "A folder name has & < > or a quote in it; that is not supported here." ;; esac
[ -n "$HOME" ] && [ -d "$HOME" ] || fail "No home folder."
echo "Folders look right: yes"

echo "Step 2 of 6: checking the script file"
GOT="$(shasum -a 256 "$S_IN" | awk '{print $1}')"
[ "$GOT" = "$EXPECT_SHA" ] || fail "The v9.1 script is not the reviewed file (hash differs). Nothing was changed."
echo "Hash matches the reviewed v9.1: yes"

AS="$HOME/Library/Application Support/MainVault-backup"
SC="$AS/make-mainvault-backup-v9.1.sh"
PL="$HOME/Library/LaunchAgents/$LABEL_ID.plist"
LG="$HOME/Library/Logs/MainVault-backup"
echo "Step 3 of 6: checking nothing is overwritten"
{ [ -e "$SC" ] || [ -L "$SC" ]; } && fail "A copy of the script is already installed. Run the uninstall first. Nothing was changed."
{ [ -e "$PL" ] || [ -L "$PL" ]; } && fail "The schedule file already exists. Run the uninstall first. Nothing was changed."
{ [ -e "$LG" ] || [ -L "$LG" ]; } && fail "The log folder already exists. Nothing was changed."
launchctl print "gui/$(id -u)/$LABEL_ID" >/dev/null 2>&1 && fail "The job is already loaded. Run the uninstall first. Nothing was changed."
echo "Nothing to overwrite: yes"

echo "Step 4 of 6: copying the script and making the log folder"
mkdir -p "$AS" "$LG" "$HOME/Library/LaunchAgents" || fail "Could not make the folders." 2
cp "$S_IN" "$SC" || fail "Could not copy the script." 2
chmod 644 "$SC"
[ "$(shasum -a 256 "$SC" | awk '{print $1}')" = "$EXPECT_SHA" ] || fail "The installed copy does not match the hash." 2
echo "Script copied and re-checked: yes"

echo "Step 5 of 6: writing the schedule file"
# Three tries a day (12:15, 18:15, 22:15). The script itself makes a zip only when the last verified one is 7+ days old.
cat > "$PL" <<PLIST || fail "Could not write the schedule file." 2
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL_ID</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$SC</string>
    <string>$SRC</string>
    <string>$DEST</string>
    <string>MainVault</string>
    <string>--auto</string>
  </array>
  <key>StartCalendarInterval</key>
  <array>
    <dict><key>Hour</key><integer>12</integer><key>Minute</key><integer>15</integer></dict>
    <dict><key>Hour</key><integer>18</integer><key>Minute</key><integer>15</integer></dict>
    <dict><key>Hour</key><integer>22</integer><key>Minute</key><integer>15</integer></dict>
  </array>
  <key>RunAtLoad</key><false/>
  <key>Nice</key><integer>10</integer>
  <key>LowPriorityIO</key><true/>
  <key>StandardOutPath</key><string>$LG/backup.log</string>
  <key>StandardErrorPath</key><string>$LG/backup.err</string>
</dict>
</plist>
PLIST
plutil -lint "$PL" >/dev/null 2>&1 && echo "Schedule file is valid: yes" || fail "The schedule file did not pass plutil -lint. It was left in place; run the uninstall." 2

echo "Step 6 of 6: loading the job (it does NOT run the backup now)"
launchctl bootstrap "gui/$(id -u)" "$PL" >/dev/null 2>&1
BST=$?
if [ "$BST" -eq 0 ] && launchctl print "gui/$(id -u)/$LABEL_ID" >/dev/null 2>&1; then
  echo "Job loaded: yes"
else
  echo "Job loaded: NO (launchctl exit status $BST)"
  fail "The job did not load. Files were written; run the uninstall, then tell me this line." 2
fi
echo "RESULT: INSTALLED. The first try is at the next 12:15, 18:15 or 22:15. A first test run now is a separate step."
echo "END"
exit 0
