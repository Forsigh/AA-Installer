#!/system/bin/sh
# AA Installer - the package record guard.
#
# The failure this exists for: com.google.android.packageinstaller is a preinstalled package, so
# "uninstall" for user 0 does not remove the APK, it flips the package to installed=false in
# /data/system/users/0/package-restrictions.xml. Once that bit is set PackageManager stops
# resolving the package, the launcher icon disappears, and every boot scan re-applies it because
# the bit is persistent. There is no audit trail after a process restart, so the caller is only
# visible in the live events buffer (pm_critical_info).
#
# What this does, without a second module and without a framework hook:
#   1. watches the restrictions file (stat only, every 2 s - no process spawn) and repairs the
#      moment PackageManager rewrites it, so a removal is undone in seconds rather than minutes;
#   2. re-checks once a minute regardless, and again 90 s after boot (the first boot heal races
#      the tail of PM's own package scan and gets overwritten);
#   3. backs off with skip_mount if the ROM ships its own Google installer at another path.
#
# It cannot veto the uninstall itself - only a framework hook, a device-admin registration or a
# manifest change (new signature) can do that. It can make the state never survive.

MODDIR=${0%/*}
LOG=/data/adb/aa-installer.log
SKIP=$MODDIR/skip_mount
PKG=com.google.android.packageinstaller
RESTRICTIONS=/data/system/users/0/package-restrictions.xml
TICK=${AA_TICK:-2}
SAFETY=${AA_SAFETY:-60}
BOOT_RECHECK=${AA_BOOT_RECHECK:-90}

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG"
  if [ "$(stat -c%s "$LOG" 2>/dev/null || echo 0)" -gt 262144 ]; then
    tail -n 400 "$LOG" >"$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG"
  fi
}

# service.sh is late, but PM can still be coming up on a slow boot
i=0
while [ $i -lt 60 ]; do
  pm list packages >/dev/null 2>&1 && break
  i=$((i+1)); sleep 2
done

check_and_heal() {
  PATH_NOW=$(pm path "$PKG" 2>/dev/null | sed 's/package://')

  if [ -z "$PATH_NOW" ]; then
    log "MISSING: package not registered - attempting restore"
    # Output is captured, never redirected into /data/adb: app_process dies with
    # "Failed transaction" when its stdout is a file on that path (SELinux label).
    OUT=$(cmd package install-existing --user 0 "$PKG" 2>&1); RC=$?
    if [ "$RC" -ne 0 ]; then
      OUT=$(pm install-existing --user 0 "$PKG" 2>&1); RC=$?
    fi
    AFTER=$(pm path "$PKG" 2>/dev/null | sed 's/package://')
    log "restore rc=$RC: $OUT"
    case "$AFTER" in
      /*) log "restore result: $AFTER" ;;
      *)  log "restore result: nothing usable (PM busy), will retry" ;;
    esac
    # who did it: PackageManager logs this as pm_critical_info in the events buffer
    logcat -d 2>/dev/null | grep "Uninstall pkg: $PKG" | tail -2 >>"$LOG"
    return
  fi

  case "$PATH_NOW" in
    /system/priv-app/AAInstaller/*|/data/app/*"$PKG"*)
      [ -f "$SKIP" ] && rm -f "$SKIP" && log "cleared skip_mount (ours is active)"
      ;;
    *)
      log "ROM has its own Google installer at $PATH_NOW - creating skip_mount"
      : >"$SKIP"
      ;;
  esac
}

log "service start (pid $$)"
check_and_heal
sleep $BOOT_RECHECK
check_and_heal

LAST_MTIME=$(stat -c %Y "$RESTRICTIONS" 2>/dev/null)
NEXT_SAFETY=$(( $(date +%s) + SAFETY ))

while true; do
  sleep $TICK
  NOW_MTIME=$(stat -c %Y "$RESTRICTIONS" 2>/dev/null)
  NOW=$(date +%s)
  if [ "$NOW_MTIME" != "$LAST_MTIME" ]; then
    # PackageManager just rewrote a package state - verify ours is still there
    LAST_MTIME="$NOW_MTIME"
    check_and_heal
  elif [ "$NOW" -ge "$NEXT_SAFETY" ]; then
    NEXT_SAFETY=$((NOW + SAFETY))
    LAST_MTIME=$(stat -c %Y "$RESTRICTIONS" 2>/dev/null)
    check_and_heal
  fi
done
