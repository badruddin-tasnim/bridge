<div align="center">

<img src="mac-app/Resources/BridgeLogoMark@2x.png" width="96" height="96" alt="Bridge Icon" />

# bridge

### **Android and Mac, seamlessly connected.**

A lightweight, native, open-source bridge between your **Android phone** and your **Mac** over local Wi-Fi. No cloud accounts, no telemetry.

<p align="center">
  <img src="https://img.shields.io/badge/Version-v1.4.5-C8F135?style=for-the-badge&labelColor=0E0F12" alt="Version 1.4.5" />
  <img src="https://img.shields.io/badge/Android-Kotlin-C8F135?style=for-the-badge&logo=android&logoColor=C8F135&labelColor=0E0F12" alt="Android Kotlin" />
  <img src="https://img.shields.io/badge/macOS-Swift_%26_SwiftUI-C8F135?style=for-the-badge&logo=apple&logoColor=C8F135&labelColor=0E0F12" alt="macOS Swift" />
  <img src="https://img.shields.io/badge/Network-100%25_Local_LAN-181B20?style=for-the-badge&labelColor=0E0F12&color=C8F135" alt="100% Local LAN" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-9BA3AD?style=for-the-badge&labelColor=0E0F12" alt="MIT License" /></a>
</p>

<p align="center">
  <a href="#-whats-new-in-v145">What's New</a> •
  <a href="#-features">Features</a> •
  <a href="#-getting-started">Getting Started</a> •
  <a href="#-pairing">Pairing</a> •
  <a href="#-security--privacy">Security</a>
</p>

<table align="center">
  <tr>
    <td align="center"><b>Mac menu bar app</b></td>
    <td align="center"><b>Android app</b></td>
  </tr>
  <tr>
    <td align="center"><img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/mac/v1.4.5/01-menu-phone.png" width="380" alt="Bridge menu bar app showing a connected phone, quick controls and Now Playing" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/android/01-android-home-connected.png" width="240" alt="Android app connected screen" /></td>
  </tr>
</table>

</div>

---

## ⚡ What's New in v1.4.5

- **Redesigned Mac app.** The menu bar app and Settings are rebuilt for macOS 26 Liquid Glass with native controls. Settings now has its own window, laid out like System Settings. Each phone is drawn with its real shape and wallpaper colors.
- **Clipboard Sync switch.** Turn clipboard sync on or off from either device; the setting syncs to the other one.
- **Stronger pairing.** The 6-digit code now only works for the first pairing. Each phone then gets its own 256-bit key, and the code allows 10 wrong guesses in total.
- **Safer file transfers.** Files received on the Mac get the normal Gatekeeper check, and folders and executables always ask first.
- **More reliable clipboard and connection.** Fixes clipboard sync silently stopping, re-copied text being ignored, old images overwriting new text, spam "Featured" notifications, endless reconnect attempts, and timeouts caused by App Nap.
- **Fewer false "harmful app" warnings.** The Android app no longer asks for `QUERY_ALL_PACKAGES` and uses a narrower accessibility setup.
- **Two phones at once,** with a phone switcher in the menu.

See the [CHANGELOG](CHANGELOG.md) for the full list.

---

## ✨ Features

### 📁 File & Folder Sharing
Send files, batches or whole folders in either direction with no size limit. Transfers go straight over your Wi-Fi with AES-256-GCM encryption and a SHA-256 check at the end. Drop files on the menu bar icon, use **Share with Bridge** in Finder, or share from Android's share sheet. Pick your own save folder on both devices.

<table align="center">
  <tr>
    <td align="center"><img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/mac/v1.4.5/03-menu-files.png" width="340" alt="Files tab in the Bridge menu" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/android/03-android-transfer-active.png" width="225" alt="Android transfer tab with progress" /></td>
  </tr>
</table>

### 📋 Clipboard Sync
Copy text or an image on one device and paste it on the other. Screenshots (`⌘⇧4`) and copied photos sync too. A switch on either device turns it off for both.

### 🔔 Notification Mirroring
Phone notifications show up in the menu's **Alerts** tab and as native Mac banners, with inline **Reply**. Noise like ongoing services is filtered out. Mac notifications can optionally go to your phone, too. Notification settings sync between both devices.

<div align="center">
  <img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/mac/v1.4.5/02-menu-alerts.png" width="360" alt="Alerts tab with mirrored phone notifications" />
</div>

### 🖥️ Phone Mirroring
Mirror your Android screen to a Mac window over Wi-Fi with hardware H.264 encoding and decoding, without USB or ADB. Click, scroll and type from your Mac, with shortcuts for Home, Back and Recents.

<div align="center">
  <img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/features/06-phone-mirroring.png" width="260" alt="Android phone mirroring window" />
</div>

### 📞 Calls on Mac
Incoming phone, WhatsApp, Telegram and Messenger calls appear as Mac banners. Accept, decline, silence, mute or end the call from your Mac. Bridge can also pause Mac audio when a call comes in.

<div align="center">
  <img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/features/07-calls-on-mac.png" width="440" alt="Incoming and active call banners on the Mac" />
</div>

### 🎵 Media & Device Controls
Control what's playing on your phone from the Mac, and Mac audio from your phone. See battery levels on both devices, get low-battery alerts, and switch ringer mode or Do Not Disturb. **Ring** finds a lost phone.

### 📱 Settings & Two Phones
Bridge's Settings window works like System Settings. Pair up to two phones, see each one's battery, connection and security, and unpair either one without affecting the other.

<div align="center">
  <img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/mac/v1.4.5/05-settings-notifications.png" width="640" alt="Bridge Settings window, Notifications page" />
</div>

---

## 🚀 Getting Started

### 1. Install on macOS (`macOS 13.0+`)

1. Download **`Bridge-v*-macOS.dmg`** from the latest [**release**](../../releases), open it, and drag **Bridge** to **Applications**.
2. Open **Bridge**. If Gatekeeper blocks it, right-click the app → **Open**, or run `xattr -cr /Applications/Bridge.app`. On macOS 15+, click **Allow** for Local Network access.
3. The Bridge icon appears in your menu bar.

<details>
<summary><b>Install from Terminal instead</b></summary>

```bash
TAG=$(curl -fsSL https://api.github.com/repos/badruddin-tasnim/bridge/releases/latest | grep -m1 '"tag_name"' | cut -d'"' -f4)
curl -L -o /tmp/Bridge-macOS.dmg "https://github.com/badruddin-tasnim/bridge/releases/download/${TAG}/Bridge-${TAG}-macOS.dmg"
hdiutil attach -nobrowse -quiet /tmp/Bridge-macOS.dmg
rm -rf /Applications/Bridge.app && cp -R /Volumes/Bridge/Bridge.app /Applications/Bridge.app
hdiutil detach /Volumes/Bridge -quiet
xattr -cr /Applications/Bridge.app
open /Applications/Bridge.app
```
</details>

### 2. Install on Android (`Android 8.0+`)

1. Download **`Bridge-v*-Android.apk`** from the latest [**release**](../../releases) on your phone and open it. If Play Protect warns about it, tap **More details → Install anyway**.
2. **Android 13+:** tap **Notification Access** or **Accessibility** once in Bridge, then go to **Settings → Apps → Bridge → ⋮ → Allow restricted settings**.
3. In Bridge, turn on **Notification Access** and the **Accessibility** service.

> [!NOTE]
> Bridge isn't on the Play Store, and it uses notification access and an accessibility service (the only way to see copies in the background on Android 10+). That's why Play Protect and some banking apps warn about it. You can read what each permission does in [SECURITY.md](SECURITY.md#8-permission-usage).

<details>
<summary><b>Install over USB with adb instead</b> (skips the restricted-settings step)</summary>

Turn on **USB debugging** (tap **Build number** 7 times in **About phone**, then enable it in **Developer options**), connect the phone, and run:

```bash
brew install --cask android-platform-tools
TAG=$(curl -fsSL https://api.github.com/repos/badruddin-tasnim/bridge/releases/latest | grep -m1 '"tag_name"' | cut -d'"' -f4)
curl -L -o /tmp/Bridge-Android.apk "https://github.com/badruddin-tasnim/bridge/releases/download/${TAG}/Bridge-${TAG}-Android.apk"
adb install -r /tmp/Bridge-Android.apk
```
</details>

<details>
<summary><b>Build from source</b></summary>

Requires macOS 13+ with Xcode Command Line Tools, and JDK 17+ with the Android SDK.

```bash
# Mac
cd mac-app
make && make install    # builds and installs to /Applications
make test               # unit tests
make dmg                # drag-to-Applications installer

# Android
cd android-app
./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```
</details>

<details>
<summary><b>Verify downloads</b></summary>

Every release includes `SHA256SUMS.txt`, and APKs are signed with Bridge's release certificate:

```bash
shasum -a 256 -c SHA256SUMS.txt
apksigner verify --print-certs Bridge-*-Android.apk
```

Expected certificate SHA-256:

```text
AC:40:63:01:B9:1F:9D:49:65:8D:37:12:3D:4C:D6:A7:F7:91:13:2C:D7:BB:3A:3F:51:F5:60:BD:60:B9:77:DC
```
</details>

---

## 🔗 Pairing

1. Put your phone and Mac on the same Wi-Fi (a phone hotspot works too).
2. Click the Bridge icon in the menu bar. If no phone is paired yet, it shows a QR code and a 6-digit code.
3. In the Android app, tap **Scan QR code**, or type the code. On networks that block discovery, tap **Enter IP address instead**.
4. Grant the permissions Bridge asks for. Calls and mirroring ask for theirs only when you turn them on.

To add a second phone, click **+** in the menu or open **Settings → Phones**. Each code works once, and after pairing every phone gets its own key.

<table align="center">
  <tr>
    <td align="center"><img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/mac/v1.4.5/04-settings-phones.png" width="460" alt="Settings, Phones page with the pairing QR code" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/badruddin-tasnim/bridge/assets/android/09-android-unpaired-pairing-screen.png" width="220" alt="Android pairing screen" /></td>
  </tr>
</table>

---

## 🔒 Security & Privacy

Bridge is fully local: devices talk directly over your Wi-Fi, with no servers, accounts or telemetry. The only internet request is the optional update check against GitHub Releases.

- **Pairing:** a 2048-bit SPEKE handshake, so the code is never sent and can't be cracked from recorded traffic. The code only works for the first pairing; after that each phone uses its own 256-bit key. The code allows 10 wrong guesses before it must be renewed.
- **Encryption:** everything after pairing (clipboard, notifications, calls, controls, files and mirroring video) is encrypted with AES-256-GCM, with protection against replay and tampering.
- **Local only:** connections from public IP addresses are refused. Repeated failed attempts trigger lockouts.
- **File safety:** executables and folders always ask before they're accepted, names are sanitized, and files received on the Mac get the normal Gatekeeper check.
- **Minimal Android permissions:** each permission is used only for the feature that needs it, and private content isn't logged.

Full details, including the cryptography and a table of every Android permission, are in **[SECURITY.md](SECURITY.md)**. To report a vulnerability, use [private vulnerability reporting](../../security/advisories/new).

---

## 🤝 Contributing

Bug reports, ideas and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## 📄 License

Released under the [MIT License](LICENSE).
