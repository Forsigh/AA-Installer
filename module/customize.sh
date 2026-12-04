#!/system/bin/sh
# Runs at Magisk-module INSTALL time (Magisk app "Install from storage").
#
# This script only reports. It never writes skip_mount: the path globs below match the AOSP
# PackageInstaller that nearly every ROM ships (a different package name, com.android.packageinstaller),
# and `pm` reports this package as installed whenever the module is already mounted - both of which
# would disable the module on a perfectly good ROM. The runtime back-off lives in service.sh, which
# checks the real package name and only then creates skip_mount.

ui_print "- AA Installer 2.8: privileged replacement for com.google.android.packageinstaller"

for d in /system/priv-app /system/app /product/priv-app /product/app /system_ext/priv-app; do
  [ -d "$d" ] || continue
  for p in "$d"/PackageInstaller* "$d"/GooglePackageInstaller*; do
    [ -e "$p" ] || continue
    ui_print "  note: $p exists (probably the AOSP installer, different package name)"
  done
done

ui_print "  providing: com.google.android.packageinstaller (privileged, INSTALL_PACKAGES)"
ui_print "  verify:  pm path com.google.android.packageinstaller"

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/system/priv-app/AAInstaller/AAInstaller.apk" 0 0 0644
set_perm "$MODPATH/system/etc/permissions/privapp-permissions-aa.xml" 0 0 0644
