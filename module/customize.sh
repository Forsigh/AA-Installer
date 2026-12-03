#!/system/bin/sh
# Runs at Magisk-module INSTALL time (Magisk app "Install from storage").
# Refuses to install on ROMs that already ship Google's Package Installer,
# because the module's whole trick is occupying that package name.

SKIP=/data/adb/modules/aa-installer/skip_mount

ui_print "- AA Installer: checking this ROM"

have_google=0
for d in /system/priv-app /system/app /product/priv-app /product/app /system_ext/priv-app; do
  [ -d "$d" ] || continue
  for p in "$d"/PackageInstaller* "$d"/GooglePackageInstaller*; do
    [ -e "$p" ] || continue
    have_google=1
    ui_print "  found: $p"
  done
done

if command -v pm >/dev/null 2>&1; then
  if pm list packages 2>/dev/null | grep -q "package:com.google.android.packageinstaller"; then
    have_google=1
    ui_print "  pm reports com.google.android.packageinstaller already installed"
  fi
fi

if [ "$have_google" = "1" ]; then
  ui_print " "
  ui_print "! This ROM already has Google's Package Installer."
  ui_print "! Android Auto accepts sideloads here without this module."
  ui_print "! Module left disabled (skip_mount) so it cannot shadow the real one."
  ui_print " "
  mkdir -p /data/adb/modules/aa-installer
  : > "$SKIP"
else
  rm -f "$SKIP"
  ui_print "  free: this ROM has no com.google.android.packageinstaller"
  ui_print "  module will provide it (privileged, INSTALL_PACKAGES)"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/system/priv-app/AAInstaller/AAInstaller.apk" 0 0 0644
set_perm "$MODPATH/system/etc/permissions/privapp-permissions-aa.xml" 0 0 0644
