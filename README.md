# AA Installer

> [!WARNING]
> **Root only.** AA Installer is a Magisk, KernelSU or APatch module. It does nothing on a phone without root, and there is no non-root version of it. The whole trick is mounting an app into `/system/priv-app` so it can hold the `INSTALL_PACKAGES` permission, and only root gets you there. If your phone is not rooted, stop here, this will not help you.

**A stand-in for `com.google.android.packageinstaller` on ROMs that ship without it.**

Android Auto hides apps you sideload. This module brings them back on rooted phones whose ROM has no Google Package Installer.

Patched Waze builds are the usual case: the app installs, opens fine on the phone, and then Android Auto never lists it, so you cannot use it on the car screen. This fixes that, permanently, including after every new patch you install.

Root is required, and there is no way around it. Android 11 or newer as well.

![AA Installer app](images/app.png)

## Which installer this replaces

Three different package installers exist on Android phones. This module only ever touches the third one.

| Package | Ships on | This module |
| --- | --- | --- |
| `com.android.packageinstaller` | AOSP, almost every ROM including HyperOS | Never touched |
| `com.miui.packageinstaller` | Xiaomi and HyperOS | Never touched |
| `com.google.android.packageinstaller` | Pixel, Samsung, some custom ROMs | Provided when missing, disabled when already there |

Your MIUI or AOSP installer keeps working exactly as before. The phone still installs apps the normal way when you do not choose AA Installer.

## The problem

Android Auto lists a sideloaded app only if the app's install record says Google's Package Installer installed it. Every Play Store install carries that stamp automatically. Anything installed another way gets a different stamp, and Android Auto quietly drops the app from its launcher. There is no "unknown sources" switch for this.

On Pixel and Samsung phones the stamp is easy to get, because those ROMs ship the package `com.google.android.packageinstaller` and other installers hand the file to it.

Many custom ROMs do not ship it. Neither do HyperOS, MIUI and most Chinese vendor ROMs. On those phones every third party installer produces the wrong stamp, which is why these all fail at the same step:

- KingInstaller
- Shizuku based installers
- ReVanced Manager or Morphe with "install as Play Store"
- Root mount installs
- Any sideloaded Car App Library app, including ones you build yourself

## What this does

The name `com.google.android.packageinstaller` is unused on those ROMs, so this module installs an app that is that package. Magisk puts it in `/system/priv-app`, which is what lets it hold the `INSTALL_PACKAGES` permission, and that permission is the only way to name `com.android.vending` as the installer of an install session.

Every APK installed through it ends up with the same record a Play Store install leaves behind:

```
installerPackageName=com.android.vending
initiatingPackageName=com.google.android.packageinstaller
```

Android Auto reads that record and lists the app.

Nothing inside Android Auto is modified. No hooks, no Xposed, no signature spoofing, no patched system framework. The module adds one privileged installer app and nothing else.

## Requirements

- **Root.** Magisk, KernelSU or APatch. Without root nothing mounts, the package is not there, and the app has no way to install anything. Tested on Magisk 31.1.
- Android 11 or newer, because the install record format this relies on starts there.
- A ROM that does not already ship `com.google.android.packageinstaller`. If one appears at another path, the module backs off (`skip_mount`) instead of shadowing it.

## Install

1. Download `aa-installer.zip` from the Releases page.
2. In the Magisk app open Modules, then Install from storage, and pick the zip.
3. Reboot.
4. Open AA Installer and check the chip under the title says PRIVILEGED.

If the chip says MODULE MISSING, the module did not mount. Check the log at `/data/adb/aa-installer.log`.

## Handing it an APK from another app

Morphe, a file manager, or anything that offers a choice of installer can fire the APK at this app instead of at the ROM's. When that happens the app installs it and closes itself: no screen to dismiss, just a short toast and then the system's own confirmation. Split sets work as well, with the base in the intent data and the splits in `EXTRA_STREAM` going into one multi-part session.

Because the install is done here, the record ends up as `initiatingPackageName=com.google.android.packageinstaller`, which is the field Android Auto checks. Selecting this app inside Morphe is therefore the shortest path from a patched APK to an app the car accepts.

## Shizuku fallback

If the module is not mounted, the app has no `INSTALL_PACKAGES` and cannot install anything. With Shizuku running, it borrows the shell's instead: `Allow Shizuku access` asks for the permission, then an install is staged through a service Shizuku starts with the shell uid and committed with `cmd package install`. The status screen shows `Shizuku: ready` once that service is bound.

Being straight about what this buys: a working install path on a phone without root, and nothing more. The initiator of a shell session is `com.android.shell`, so an app installed that way is **not** seen by Android Auto — that still needs the module, because only a package literally named `com.google.android.packageinstaller` can produce the record the car checks.

## Staying installed

AA Installer is an ordinary package to PackageManager, so a launcher long-press or Settings can remove it for the user. On a preinstalled package that does not delete the APK, it flips the install record to `installed=false`, the icon disappears, and every boot scan re-applies that state. 3.0 closes it two ways, both automatic.

**Device admin.** The app ships an empty `DeviceAdminReceiver` that requests no policies. While it is active the platform refuses to delete the package at all (`DELETE_FAILED_DEVICE_POLICY_MANAGER`), so the uninstall never happens instead of being repaired afterwards. `service.sh` arms it by itself on first boot, so there is nothing to do after flashing. To check or re-arm by hand:

```sh
adb shell dumpsys device_policy | grep AdminReceiver
adb shell dpm set-active-admin com.google.android.packageinstaller/.AdminReceiver
```

Nothing about the device changes: no policies are requested, so it cannot lock, wipe or watch anything. The app's own screen shows the state as `Uninstall-proof`.


**Record guard.** `service.sh` watches `/data/system/users/0/package-restrictions.xml` by mtime every two seconds and restores the record within seconds if PackageManager ever writes `installed=false` for it, then logs the caller line from the events buffer to `/data/adb/aa-installer.log`. It re-checks once a minute as a floor, and twice around boot.

To remove the module later, deactivate the admin first:

```sh
adb shell dpm remove-active-admin com.google.android.packageinstaller/.AdminReceiver
```

then remove the module and reboot. The admin is registered as non-test, so that command needs root or a factory reset if root is gone.


## Use

Three ways, all producing the same record:

1. Open AA Installer and tap Install APK, then pick the file.
2. Tap any APK in a file manager and choose AA Installer. It registers for VIEW, SEND and INSTALL_PACKAGE.
3. From a shell:

```sh
su -c 'am start -n com.google.android.packageinstaller/.MainActivity \
  -a android.intent.action.VIEW -d file:///sdcard/Download/app.apk \
  -t application/vnd.android.package-archive'
```

Patch managers see it too. Morphe and ReVanced Manager list it in their installer picker, so you can keep your normal patching flow and just choose AA Installer as the installer.

## Apps that are already installed

You do not have to uninstall anything.

The install record is written when an app is installed and cannot be edited afterwards, because PackageManager rebuilds it at boot. The way to change it is an update install of the app over itself: same signature, data kept, record rewritten.

In the app: tap Fix Android Auto record and pick the app.

From a shell:

```sh
am start -n com.google.android.packageinstaller/.MainActivity \
  -a com.google.android.packageinstaller.FIX_RECORD --es pkg com.waze
```

App data, logins and settings survive, because this is an update and not a reinstall. Apps that ship as split APKs are reinstalled as one multi-part session.

## Verify

```sh
adb shell dumpsys package com.waze | grep -E "installerPackageName|initiatingPackageName"
```

You want:

```
installerPackageName=com.android.vending
initiatingPackageName=com.google.android.packageinstaller
```

Then open Android Auto on the phone, go to Customize launcher, and the app is there.

## Updating

Two routes, both keep the same package record and the same privileged permission, because both sign with the same key and only ever increase `versionCode`.

**From the Magisk app.** `module.prop` carries an `updateJson` pointing at this repo, so when a release is out the module list shows an update arrow and installs the new zip in place. Nothing to download by hand.

**From the app itself.** `Check for updates` asks GitHub for the newest release, downloads `AAInstaller.apk`, compares `versionCode` and installs it over itself through the same session it uses for everything else. The update lands as an updated system app in `/data/app`; the copy inside the module stays behind until the zip is flashed, which is harmless because the newer copy wins.

**Cutting a release** (for whoever does the next one):

1. bump `versionCode`/`versionName` in the APK and `module.prop` together
2. build and sign with `keys/aa-installer.jks` — never a new key
3. publish a release containing **both** `AAInstaller.apk` (exactly that name; the in-app updater looks for it) and the module zip
4. update `update.json` on `main` to the new tag

The signing key is the one thing that cannot change. A build signed by a different key cannot update this package — PackageManager refuses with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, and the only way in is uninstall and reinstall, which loses the record Android Auto depends on. The certificate fingerprint is `4ce58d60ede41527a4f5933266edc43255bce0cd8bc1505d0334c1a6e5717d69`; if a future build shows anything else, it is not ours.

**Do not** replace the APK inside the module and reboot. PackageManager caches a system app's parse per path, so it keeps reporting the old version and the app stops launching with "Activity class does not exist". Both routes above avoid that.

**Coming from 2.8 or older**, the key did change once: those builds were signed with a throwaway key that no longer exists. Clear the old record first, then install:

```sh
adb shell pm uninstall --user 0 com.google.android.packageinstaller
adb shell cmd package uninstall-system-updates com.google.android.packageinstaller
```


## Tested on

- Xiaomi 17 Ultra (nezha), xiaomi.eu HyperOS 3, Android 16, Magisk 31.1.
- Patched Waze builds installed through this module, which then appear in Android Auto with the stock launcher restriction bypassed.
- Install records verified with `dumpsys package` after each install and after reboots.

Other Xiaomi devices on xiaomi.eu behave the same way, since the missing package is the same on all of them. Reports from other ROMs and devices are welcome in Issues.

## Limits

- No root, no module. There is no unrooted build and there cannot be one, so please do not open an issue asking for one.
- Play Store auto update will overwrite a patched app you installed. Turn auto update off for those apps.
- This does not change your Play Integrity verdict. That is a separate problem with separate fixes.
- On a ROM that already ships Google's Package Installer this module does nothing and disables itself.
- The app is signed with this project's own key, not with Google's, and is not on any store. That is deliberate and must stay that way: see Updating for the fingerprint that every release must carry.

## Uninstall

Remove the module in the Magisk app, then reboot. Apps installed through it keep their install record, so Android Auto keeps showing them. The installer app disappears.

## License

MIT. See LICENSE.
