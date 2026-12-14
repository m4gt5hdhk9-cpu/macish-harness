#!/bin/bash
# uninstall-backup-autopilot-v1.sh  (written 2026-12-13; NOT yet reviewed by a different thread; NOT tested on a real Mac)
# Stops the weekly-backup job. It does not delete anything: it unloads the job and RENAMES the schedule file to
# com.local.mainvault-backup.plist.disabled (macOS only loads files ending in .plist). Backups, the status file, the log
# folder and the script copy are left alone. Prints yes/no only.
# How to run:  bash <drag this file>      Last two lines: "RESULT: ..." then "END".
echo "START uninstall-backup-autopilot v1 (3 steps)"
export LC_ALL=C
exec 2>/dev/null
LABEL_ID="com.local.mainvault-backup"
PL="$HOME/Library/LaunchAgents/$LABEL_ID.plist"
echo "Step 1 of 3: unloading the job"
if launchctl print "gui/$(id -u)/$LABEL_ID" >/dev/null 2>&1; then
  launchctl bootout "gui/$(id -u)/$LABEL_ID" >/dev/null 2>&1
  launchctl print "gui/$(id -u)/$LABEL_ID" >/dev/null 2>&1 && { echo "Job still loaded: YES"; echo "RESULT: FAIL. The job did not unload."; echo "END"; exit 2; }
  echo "Job was loaded and is now unloaded: yes"
else
  echo "Job was loaded: no"
fi
echo "Step 2 of 3: disabling the schedule file"
if [ -e "$PL" ]; then
  [ -e "$PL.disabled" ] && { echo "RESULT: FAIL. A .disabled file already exists; nothing renamed."; echo "END"; exit 2; }
  mv "$PL" "$PL.disabled" && echo "Schedule file renamed to .disabled: yes" || { echo "Schedule file renamed: NO"; echo "RESULT: FAIL."; echo "END"; exit 2; }
else
  echo "Schedule file present: no"
fi
echo "Step 3 of 3: checking"
if launchctl print "gui/$(id -u)/$LABEL_ID" >/dev/null 2>&1; then echo "Job loaded now: YES"; echo "RESULT: FAIL."; echo "END"; exit 2; fi
[ -e "$PL" ] && { echo "Schedule file still active: YES"; echo "RESULT: FAIL."; echo "END"; exit 2; }
echo "RESULT: UNINSTALLED. No backups, logs or scripts were deleted."
echo "END"
exit 0
