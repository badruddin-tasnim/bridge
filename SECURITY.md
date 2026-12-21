# Security Policy

## Supported Versions

| Version | Supported | Security Policy |
| :--- | :---: | :--- |
| **1.4.5+** | :white_check_mark: | Current release. Adds one-time pairing codes with per-device keys, a 10-guess code budget, Gatekeeper quarantine for received files, and Android share-intent and manifest hardening. |
| **1.4.0 – 1.4.1** | :warning: | Security fixes only on request. The 6-digit pairing code is a permanent password on these versions: upgrade to `v1.4.5`. |
| **1.3.5** | :x: | Superseded. Upgrade to `v1.4.5+`. |
| **1.3.0 – 1.3.2** | :x: | Superseded by `v1.3.5+`. Upgrade to `v1.4.0+` for SPEKE PAKE and encrypted control, file, and mirroring streams. |
| **< 1.3.0** | :x: | Unsupported. |

---

## Security Model & Current Architecture

**Bridge** operates on a **100% local, zero-cloud model**: all device communication stays on your local Wi-Fi or personal hotspot with no external servers or telemetry (aside from optional GitHub Releases update checks).

### 1. 2048-Bit SPEKE Password-Authenticated Key Exchange (PAKE)
- Pairing authentication uses **SPEKE (Simple Password Exponential Key Exchange)** over the **RFC 3526 Group 14 (2048-bit MODP)** safe prime $p = 2q + 1$:
  - Both peers derive a prime-order Subgroup generator $g = H(\text{"bridge-speke-v1"}, \text{PairingCode}, \text{ClientNonce})^2 \bmod p$ and exchange ephemeral Diffie-Hellman public elements ($A = g^a \bmod p$, $B = g^b \bmod p$).
  - Neither the 6-digit pairing code nor any static hash of it is ever transmitted before Diffie-Hellman key agreement, preventing offline brute-force recovery of the 6-digit code from recorded handshakes and providing **Perfect Forward Secrecy (PFS)**.
  - Public group elements are validated in $[2, p - 2]$ to reject small-subgroup and trivial-element attacks, and mutual transcript key-confirmation proofs (`auth` and `welcome`) are verified in constant time before any session data is accepted.

### 1a. One-Time Pairing Code & Per-Device Keys
- The 6-digit code is used **only for the first pairing**. Once that handshake succeeds, the Mac generates a random 128-bit device id and a 256-bit secret for that phone and sends them inside the encrypted session (`device_credential`). Every later reconnect runs the same SPEKE handshake with the 256-bit secret as the password, and the `hello` carries only the device id. The secret is never sent in the clear.
- Keys live in `~/Library/Application Support/Bridge/device_keys.json` (POSIX `0600`) on the Mac and in the app's private storage on Android. Unpairing a phone revokes its key and rotates the 6-digit code. "Unpair all" revokes every key.
- **Two phones at a time:** while two phones are connected, pairing another phone with the code is refused, even if the code is correct. Phones that already have a device key still reconnect normally.
- **Code-guess budget:** 10 wrong pairing-code proofs in total (persisted across restarts) switch code pairing off (`denied: pairing_locked`). Opening the Bridge menu on the Mac creates a fresh code and turns pairing back on. Phones that already have a key are not affected. An attacker on the LAN therefore gets at most 10 guesses out of 1,000,000 per code.

### 2. End-to-End AES-256-GCM Session Encryption (`TCP :8765`)
- Upon completing the SPEKE handshake, Bridge derives independent 256-bit directional keys (`c2sKey` for Android $\to$ Mac and `s2cKey` for Mac $\to$ Android).
- Every post-handshake message on `TCP :8765` (clipboard text, clipboard images, mirrored notifications, inline replies, settings sync, and file-transfer control headers) is encapsulated in an authenticated **AES-256-GCM** frame (`{"type":"enc","seq":<u64>,"d":"<base64(iv + ciphertext + tag)>"}`):
  - **96-bit IV:** 4-byte CSPRNG salt + 8-byte big-endian monotonic sequence number (`seq`).
  - **AAD:** Binds both direction and sequence number (`"bridge-v1:<direction>:<seq>"`) with a 128-bit authentication tag, preventing tampering, direction reflection, out-of-order injection, and replay.
  - Any unencrypted post-handshake packet is rejected immediately and terminates the connection.

### 3. Local Network Boundary Enforcement
- Bridge accepts connections **only from private/local network ranges** (RFC 1918: `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, link-local `169.254.0.0/16`, CGNAT `100.64.0.0/10`, loopback, and IPv6 `fe80:`/`fc`/`fd`).
- Any connection attempt originating from a public WAN IP address is rejected.
- Pairing codes on macOS are stored with POSIX `0600` permissions (`~/.bridge_pairing_code`), as are per-device keys.

### 4. Brute-Force & Denial-of-Service Defense
- **Per-IP Exponential Lockout:** 5 failed handshake attempts from an IP within 60 seconds trigger a 60-second lockout, doubling exponentially on consecutive violations up to 960 seconds (`16x`).
- **Global Handshake Rate-Limiting:** 10 failed handshake attempts across all IPs within 60 seconds trigger a 30-second global handshake lockout (`globalLockoutUntil`).
- **Anti-Replay Nonce Caching:** Caches up to 256 recent `clientNonce` values to reject replayed `hello` packets.
- **Unauthenticated Handshake Timeout:** Unauthenticated sockets that do not complete the SPEKE handshake within 15 seconds are disconnected.
- **Memory & Connection Bounds:** Unauthenticated sockets are limited to 8 KB buffers and 4 concurrent unauthenticated connections (8 total concurrent connections).

### 5. Encrypted File & Folder Transfers
- **Protected Session Token & Data-Socket Auth Proof:** Per-transfer 256-bit `token` values are exchanged exclusively inside the AES-256-GCM encrypted `:8765` control channel. When connecting to the dedicated transfer TCP socket, the client never transmits the raw `token`; instead it presents a one-way binder `auth = SHA-256("bridge-file-auth-v1:" + token + ":" + id + ":" + offset)` verified in constant time.
- **AES-256-GCM Chunk Framing:** File chunks and folder archives are encrypted on the dedicated data socket using **AES-256-GCM** (`SHA-256(token + ":bridge-file-encryption")`) with a fresh 12-byte random IV/nonce per 64 KB frame and 128-bit authentication tags.
- **SHA-256 Integrity Digests:** Completed transfers verify SHA-256 checksums before moving files out of `.part` staging files.
- **Path Traversal & Symlink Protection:** Incoming filenames and archive entries are sanitized (`sanitizeFileName`), stripping path separators (`/` and `\`), control characters, null bytes, and leading dots. Folder archive extraction rejects symbolic links to prevent symlink escapes.
- **Executable Guard & Save Location:** Auto-accepting incoming non-executable files from an authenticated paired device is enabled by default and can be toggled off at any time in Settings (`autoAcceptIncomingFiles`). Even when auto-accept is enabled, both platforms always require manual confirmation for executable, script, bundle, and shortcut extensions (`.app`, `.command`, `.workflow`, `.scpt`, `.sh`, `.py`, `.jar`, `.webloc`, `.apk`, `.dmg`, `.pkg`, `.exe`, etc.) as well as folder archives.
- **Folders and resumes always confirmed:** folder archives always need manual confirmation, and a `"resume": true` offer or a re-sent `file_request` only resumes a transfer the user already accepted. A resumed transfer can't change the file name or extension.
- **Gatekeeper quarantine (macOS):** received files and extracted folders get the `com.apple.quarantine` attribute, so apps and scripts that arrive over Bridge get the same Gatekeeper check as browser and AirDrop downloads.
- **OS Metadata Filtering:** System metadata files (`.DS_Store`, `__MACOSX`, `Thumbs.db`, `.Trashes`, `.Spotlight-V100`, `._*`) are skipped during folder packaging.

### 6. Encrypted Phone Mirroring Video Stream (`PhoneMirrorStreamCipher`)
- Ephemeral session offers (`request_start` / `stream_offer`) exchange one-time 256-bit `token` values exclusively inside the AES-256-GCM encrypted `:8765` control channel.
- Before streaming, the Android sender (`ScreenMirrorForegroundService`) must present a one-way handshake proof `SHA-256("bridge-mirror-auth-v1:<token>:<width>:<height>:<rotation>")` verified in constant time alongside a 10-second handshake timeout and bounded receive buffers.
- Every video config, H.264 frame, and geometry packet is encrypted with **AES-256-GCM** using `SHA-256("<token>:bridge-mirror-encryption")`, a monotonic 12-byte IV (`4-byte random salt + 8-byte seq`), and header/sequence AAD binding (`bridge-mirror-pkt-v1:<type>:<flags>:<ptsUs>:<seq>`).
- Both Android (`PhoneMirrorController`, `ScreenMirrorForegroundService`) and macOS (`PhoneMirrorManager`) reject any non-private/public IP address on the mirror socket.

### 7. Private Content Protection & Android Manifest Hardening
- Clipboard text, notification bodies, inline reply text, and remote mirroring text inputs are not logged in plaintext (using redacted lengths or truncated SHA-256 hashes for diagnostics). Release Android builds strip `Log.v/d/i` entirely.
- **Clipboard Sync switch:** turning clipboard sync off on either device turns it off on both. While it is off, neither app sends clipboard text or images, and incoming clipboard items are dropped without touching the local clipboard.
- **Share-intent restriction:** Bridge only accepts third-party `content://` URIs from the Android share sheet. `file://` URIs and Bridge's own `content://` URIs are rejected, so another app can't make Bridge send its private files (such as the pairing code) to the Mac.
- **Smaller permission footprint:** no `QUERY_ALL_PACKAGES` (a launcher-only `<queries>` block is used instead), and the accessibility service subscribes only to the events it uses instead of `typeAllMask`. Cleartext HTTP is disabled (`usesCleartextTraffic="false"`).
- `android:allowBackup="false"` prevents cloud backup extraction of local preferences.
- Internal receivers and helper components (`FileTransferActionReceiver`, `MacAlertDismissReceiver`, `PhoneFinderActionReceiver`, `ScreenMirrorActionReceiver`, `ScreenCaptureConsentActivity`) set `android:exported="false"`.

### 8. Permission Usage

| Permission | Why Bridge needs it | Source |
| :--- | :--- | :--- |
| `BIND_NOTIFICATION_LISTENER_SERVICE` | Reads phone notifications and calls to mirror them to the Mac, and sends replies, dismissals and call actions back. | [`BridgeNotificationListenerService.kt`](android-app/app/src/main/java/com/link/clipboardsync/BridgeNotificationListenerService.kt) |
| `BIND_ACCESSIBILITY_SERVICE` | Detects copy events on Android 10+ and performs taps and text input during Phone Mirroring. Nothing else is read or logged. | [`ClipboardSyncAccessibilityService.kt`](android-app/app/src/main/java/com/link/clipboardsync/ClipboardSyncAccessibilityService.kt) |
| `FOREGROUND_SERVICE_MEDIA_PROJECTION` | Captures the screen only while a Mirror Phone session you approved is running. | [`ScreenMirrorForegroundService.kt`](android-app/app/src/main/java/com/link/clipboardsync/ScreenMirrorForegroundService.kt) |
| `ANSWER_PHONE_CALLS`, `READ_PHONE_STATE` | Accept and End Call actions and ringing state, only when Calls on Mac is on. | [`PhoneCallMonitor.kt`](android-app/app/src/main/java/com/link/clipboardsync/PhoneCallMonitor.kt) |
| `ACCESS_NOTIFICATION_POLICY`, `MODIFY_AUDIO_SETTINGS` | Ringer mode, Do Not Disturb, call mute, volume and Ring Phone from the Mac. | [`PhoneControlManager.kt`](android-app/app/src/main/java/com/link/clipboardsync/PhoneControlManager.kt) |
| `INTERNET` | Local sockets to the Mac, and HTTPS update checks against GitHub Releases. | [`NetworkSyncClient.kt`](android-app/app/src/main/java/com/link/clipboardsync/NetworkSyncClient.kt) |
| `CAMERA` | Only while scanning the pairing QR code. Frames are decoded in memory and discarded. | [`MainActivity.kt`](android-app/app/src/main/java/com/link/clipboardsync/MainActivity.kt) |
| `POST_NOTIFICATIONS` | The ongoing connection notification, transfer progress and mirroring controls. | [`ClipboardSyncForegroundService.kt`](android-app/app/src/main/java/com/link/clipboardsync/ClipboardSyncForegroundService.kt) |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | Keeps the connection alive while the phone is locked. | [`MainActivity.kt`](android-app/app/src/main/java/com/link/clipboardsync/MainActivity.kt) |

---

## Reporting a Vulnerability

If you discover a security vulnerability or weakness in Bridge, please **do not open a public issue**. Instead, report it responsibly:

1. Submit a private report via GitHub's [**Private Vulnerability Reporting**](../../security/advisories/new) tab.
2. Include a description of the vulnerability, affected version(s), attack surface (`Android`, `macOS`, or `Wire Protocol`), and reproducible steps.

Valid reports are triaged promptly and credited in release notes and advisories once a fix is published.
