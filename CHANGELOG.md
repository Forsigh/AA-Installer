# Changelog

## 3.2 — 2026-12-05

- Shizuku fallback: when the module is not mounted the app has no `INSTALL_PACKAGES`, so it asks
  Shizuku for shell access, stages the APK through a user service running as uid 2000 and commits
  it with `cmd package install`. Status screen reports `Shizuku: ready` once bound.
- Honest limit, stated in the README: a shell-initiated install records `initiator=com.android.shell`,
  which Android Auto does not accept. The module stays mandatory for the car.
- Hand-written `IUserService` binder instead of AIDL (`aidl.exe` rejects import paths on this build host).
## 3.1 — 2026-12-05

- In-app updater: `Check for updates` reads the project's latest GitHub release, downloads
  `AAInstaller.apk`, compares `versionCode` and installs it over itself. Same key, so the record and
  the privileged permission survive; the update lands as an updated system app.
- Magisk one-tap updates: `module.prop` now carries `updateJson`, so the Magisk app offers new
  releases and installs the zip in place.
- Guard fixes: `pm path` output is validated before any `skip_mount` decision (a PM error string was
  being taken as a package path and could disable the mount on the next boot), the record restore
  retries up to five times and verifies each attempt, and the service now waits for
  `sys.boot_completed` instead of racing the tail of PackageManager's scan.
- Version row on the status screen.

## 3.0 — 2026-12-04

- The device-admin uninstall veto arms itself at boot; re-arms after any record restore.
- Installs handed over by another app (Morphe's installer picker, a file manager) install and close
  immediately instead of parking the UI in front of the system dialog.
- Multi-part hand-off: base in the intent data, splits in `EXTRA_STREAM`, one session.
- `file://` URIs from another app's cache fall back to the raw path.
- `Uninstall-proof` row read from `DevicePolicyManager`.

## 2.9 — 2026-12-04

- `DeviceAdminReceiver` (no policies) so the platform itself refuses to delete the package.
- `service.sh` rewritten as a record guard: 2 s mtime watch on
  `/data/system/users/0/package-restrictions.xml`, restore within seconds, caller line captured from
  the events buffer.
- `customize.sh` no longer writes `skip_mount` on a `PackageInstaller*` directory match.
- New signing key (`CN=AA Installer`), versionCode 20.

## 2.8 — 2026-12-03

- Superseded, mismatched pair (module.prop 2.8/18 with a 2.7/17 APK). Do not use.

## 2.7 — 2026-12-03

- Privileged `com.google.android.packageinstaller` stand-in: installs record
  `initiator=com.google.android.packageinstaller`, `installer=com.android.vending`.
- Record repair through `/data/adb/aa-install.sh`.
