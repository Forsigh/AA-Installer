#!/system/bin/sh
# Late-boot guard. If the ROM turns out to have Google's Package Installer
# AFTER we are already mounted (e.g. an OTA added it), stop shadowing it:
# create skip_mount so the next boot leaves the real one alone, and say so in
# the module log rather than failing silently.

MODDIR=${0%/*}
LOG=/data/adb/aa-installer.log
SKIP=$MODDIR/skip_mount

# wait for package manager (service.sh runs late, but be patient on slow boots)
i=0
while [ $i -lt 40 ]; do
  if pm list packages >/dev/null 2>&1; then break; fi
  i=$((i+1)); sleep 2
done

OURS=$(pm path com.google.android.packageinstaller 2>/dev/null | sed 's/package://')
echo "$(date '+%Y-%m-%d %H:%M:%S') boot: ours=$OURS" >> "$LOG"

if [ -z "$OURS" ]; then
  echo "$(date '+%Y-%m-%d %H:%M:%S') WARN: package not registered - check module mount" >> "$LOG"
  exit 0
fi

case "$OURS" in
  /system/priv-app/AAInstaller/*|/data/app/*com.google.android.packageinstaller*)
    echo "$(date '+%Y-%m-%d %H:%M:%S') OK: ours is active at $OURS" >> "$LOG"
    rm -f "$SKIP"
    ;;
  *)
    echo "$(date '+%Y-%m-%d %H:%M:%S') ROM has its own Google installer at $OURS - disabling this module for next boot" >> "$LOG"
    : > "$SKIP"
    ;;
esac
