# Android XR development

The shared Home Manager environment sets up both hosts to build Android XR apps for Galaxy XR with the [Jetpack XR SDK](https://developer.android.com/develop/xr/jetpack-xr-sdk). The NixOS host is x86_64 and the Mac uses Apple silicon. Each host gets these:

- Android Studio Canary (`android-studio-canary`), the channel Google's Android XR setup asks for. Nixpkgs updates it, so it can be behind Google's newest Canary build.
- The managed Android SDK at `ANDROID_HOME`. It has the Android XR headset system image `system-images;android-34;android-xr-v3-playstore` in the ABI the host runs: arm64-v8a on the Mac and x86_64 on NixOS. It also has platform 34, which the image needs.
- The JDK, `adb`, and the emulator that the [Android SDK setup](flutter.md#sdk-versions-and-writable-caches) already provides.

The Jetpack XR libraries are Gradle dependencies from Google's Maven repository, so a project fetches them and the host does not install them. For example:

```kotlin
implementation("androidx.xr.compose:compose:1.0.0-rc01")
```

Check the [Jetpack XR release notes](https://developer.android.com/jetpack/androidx/releases/xr-compose) for the current versions.

## Create an XR headset emulator

Google lists macOS on Apple silicon and Windows as supported hosts for the XR emulator. The x86_64 Linux image is in Google's repository and is installed on NixOS, but Google does not list Linux as a supported host, so it might not boot there.

In Android Studio Canary, open **Device Manager** and select **Add a new device** > **Create Virtual Device**. Select the **XR** form factor and the **XR Headset** profile, and then select the Android XR system image.

From a terminal on the Mac, run:

```sh
avdmanager create avd -n xr-headset -d xr_headset_device \
  -k "system-images;android-34;android-xr-v3-playstore;arm64-v8a"
emulator -avd xr-headset
```

On NixOS, use `x86_64` in place of `arm64-v8a`. The configuration does not create this AVD on apply. `my.mobileDevices` creates only Google APIs phone AVDs.

## Connect a Galaxy XR headset

Turn on developer options and USB debugging on the headset. Connect it over USB and accept the debugging prompt in the headset. Then run:

```sh
adb devices
```

The headset must show as `device`. On NixOS, systemd gives the logged-in user access to the USB device, so no udev rule is necessary. On macOS, no setup is necessary.

## Update the XR system image

`android-sdk-release` pins the XR image from the `google_xr` system image list beside the Google APIs images. Run it to pick up a new revision:

```sh
nix run .#android-sdk-release -- -o packages/android-sdk-repo.json
```

When Google moves the headset image to a new tag or API level, change `XR_IMAGE_TAG` or `XR_API` in `scripts/android-sdk-release`, and then run it again. The XR platform is pinned only to hold the XR image and gets no Google APIs image, so the script refuses an `XR_API` that is also a declared phone platform.
