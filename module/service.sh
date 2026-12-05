#!/system/bin/sh
# AA Installer - uninstall veto + package record guard.
#
# The failure this exists for: com.google.android.packageinstaller is a preinstalled package, so
# "uninstall" for user 0 does not remove the APK, it flips the package to installed=false in
# /data/system/users/0/package-restrictions.xml. Once that bit is set PackageManager stops
# resolving the package, the launcher icon disappears, and every boot scan re-applies it because
# the bit is persistent.
#
# What this does, without a second module and without a framework hook:
#   1. arms the device admin, which is the one uninstall veto the platform enforces: while it is
#      active PackageManager refuses to delete this package for any caller (root shell included,
#      it answers DELETE_FAILED_DEVICE_POLICY_MANAGER). Root can arm it, so nothing is manual;
#   2. waits for boot_completed, then restores the record and arms the admin, retrying until both
#      actually stick - the first attempt races the tail of PM's own package scan;
#   3. watches the restrictions file (stat only, every 2 s - no process spawn) and repairs the
#      moment PackageManager rewrites it, so a removal is undone in seconds rather than minutes;
#   4. backs off with skip_mount only on a real foreign path, never on a PM error string.

MODDIR=${0%/*}
LOG=/data/adb/aa-installer.log
SKIP=$MODDIR/skip_mount
PKG=com.google.android.packageinstaller
ADMIN=$PKG/.AdminReceiver
RESTRICTIONS=/data/system/users/0/package-restrictions.xml
TICK=${AA_TICK:-2}
SAFETY=${AA_SAFETY:-60}
BOOT_RECHECK=${AA_BOOT_RECHECK:-90}
TRIES=${AA_TRIES:-5}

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

i=0
while [ $i -lt 120 ]; do
  [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && break
  i=$((i+1)); sleep 2
done

# Idempotent: a second call on an already-active admin is a no-op. Verified, not assumed.
arm_admin() {
  pm path "$PKG" >/dev/null 2>&1 || return
  dumpsys device_policy 2>/dev/null | grep -q "AdminReceiver" && return
  OUT=$(dpm set-active-admin "$ADMIN" 2>&1); RC=$?
  log "admin arm rc=$RC: $OUT"
}

path_now() { pm path "$PKG" 2>/dev/null | sed 's/package://' | head -1; }

restore_record() {
  log "MISSING: package not registered - attempting restore"
  n=1
  while [ "$n" -le "$TRIES" ]; do
    OUT=$(cmd package install-existing --user 0 "$PKG" 2>&1); RC=$?
    if [ "$RC" -ne 0 ]; then
      OUT=$(pm install-existing --user 0 "$PKG" 2>&1); RC=$?
    fi
    AFTER=$(path_now)
    case "$AFTER" in
      /*) log "restore try $n rc=$RC -> $AFTER"
          logcat -d -t 400 2>/dev/null | grep "Uninstall pkg: $PKG" | tail -3 >>"$LOG"
          arm_admin
          return ;;
      *)  log "restore try $n rc=$RC: $OUT -> nothing yet" ;;
    esac
    n=$((n+1)); sleep 4
  done
  # last resort: the caller line still tells us who did it, even if PM is not cooperating
  logcat -d -t 400 2>/dev/null | grep "Uninstall pkg: $PKG" | tail -3 >>"$LOG"
}

check_and_heal() {
  PATH_NOW=$(path_now)

  if [ -z "$PATH_NOW" ]; then
    restore_record
    return
  fi

  case "$PATH_NOW" in
    /system/priv-app/AAInstaller/*|/data/app/*"$PKG"*)
      [ -f "$SKIP" ] && rm -f "$SKIP" && log "cleared skip_mount (ours is active)"
      ;;
    /*)
      log "ROM has its own Google installer at $PATH_NOW - creating skip_mount"
      : >"$SKIP"
      ;;
    *)
      # pm printed an error string, not a path. Never act on that: doing so is how the module
      # ended up with a stray skip_mount and appeared to vanish after the next reboot.
      log "pm path returned something unusable ($PATH_NOW) - leaving the mount alone"
      ;;
  esac
}

log "service start (pid $$)"
check_and_heal
arm_admin
sleep $BOOT_RECHECK
check_and_heal
arm_admin

LAST_MTIME=$(stat -c %Y "$RESTRICTIONS" 2>/dev/null)
NEXT_SAFETY=$(( $(date +%s) + SAFETY ))

while true; do
  sleep $TICK
  NOW_MTIME=$(stat -c %Y "$RESTRICTIONS" 2>/dev/null)
  NOW=$(date +%s)
  if [ "$NOW_MTIME" != "$LAST_MTIME" ]; then
    LAST_MTIME="$NOW_MTIME"
    check_and_heal
  elif [ "$NOW" -ge "$NEXT_SAFETY" ]; then
    NEXT_SAFETY=$((NOW + SAFETY))
    LAST_MTIME=$(stat -c %Y "$RESTRICTIONS" 2>/dev/null)
    check_and_heal
    arm_admin
  fi
done
