package com.link.clipboardsync

import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigInteger
import java.net.InetAddress
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class BridgeCoreUnitTest {

    @Test
    fun isPrivateLocalAddress_acceptsPrivateAndLoopback_rejectsPublicAndMalformed() {
        val allowed = listOf(
            "127.0.0.1",
            "localhost",
            "::1",
            "10.0.0.1",
            "10.255.255.254",
            "172.16.0.1",
            "172.31.255.254",
            "192.168.1.42",
            "169.254.10.20",
            "100.64.0.1",
            "100.127.255.254",
            "fe80::1%en0",
            "fd12:3456:789a::1",
            "::ffff:192.168.1.10"
        )
        for (addr in allowed) {
            assertTrue("Expected local/private address to be allowed: $addr", NetworkSyncClient.isPrivateLocalAddress(addr))
        }

        val rejected = listOf(
            null,
            "",
            "   ",
            "8.8.8.8",
            "1.1.1.1",
            "172.15.255.255",
            "172.32.0.1",
            "192.169.1.1",
            "100.63.255.255",
            "100.128.0.1",
            "256.168.1.1",
            "example.com"
        )
        for (addr in rejected) {
            assertFalse("Expected non-private/invalid address to be rejected: $addr", NetworkSyncClient.isPrivateLocalAddress(addr))
        }
    }

    @Test
    fun constantTimeEquals_and_generateSecureNonce_behaveCorrectly() {
        assertTrue(NetworkSyncClient.constantTimeEquals("abc123", "abc123"))
        assertFalse(NetworkSyncClient.constantTimeEquals("abc123", "abc124"))
        assertFalse(NetworkSyncClient.constantTimeEquals("abc", "abcd"))
        assertFalse(NetworkSyncClient.constantTimeEquals("", ""))
        assertFalse(NetworkSyncClient.constantTimeEquals(null, "abc"))

        val n1 = NetworkSyncClient.generateSecureNonce()
        val n2 = NetworkSyncClient.generateSecureNonce()
        assertEquals(32, n1.length)
        assertTrue(n1.matches(Regex("^[0-9a-f]{32}$")))
        assertNotEquals(n1, n2)
    }

    @Test
    fun clipboardPayload_roundTrip_and_sha256() {
        val original = ClipboardPayload(
            type = "clip",
            hash = ClipboardPayload.computeSHA256("hello bridge"),
            text = "hello bridge",
            timestamp = 1700000000000L,
            device = "Pixel 8"
        )
        val parsed = ClipboardPayload.fromJsonString(original.toJsonString())
        assertNotNull(parsed)
        assertEquals("clip", parsed!!.type)
        assertEquals(original.hash, parsed.hash)
        assertEquals("hello bridge", parsed.text)
        assertEquals("Pixel 8", parsed.device)

        assertNull(ClipboardPayload.fromJsonString("not-valid-json"))

        // Deterministic handshake digest vector matching macOS server
        assertEquals(
            "a665a45920422f9d417e4867efdc4fb8a04a1f3fff1fa07e998e86f7f7a27ae3",
            ClipboardPayload.computeSHA256("123")
        )
    }

    @Test
    fun sanitizeFileName_blocksTraversalAndInvalidNames() {
        assertEquals("passwd", BridgeFileTransferManager.sanitizeFileName("../../../../etc/passwd"))
        assertEquals("TransferredFile", BridgeFileTransferManager.sanitizeFileName(".."))
        assertEquals("TransferredFile", BridgeFileTransferManager.sanitizeFileName("."))
        assertEquals("TransferredFile", BridgeFileTransferManager.sanitizeFileName("   "))
        assertEquals("_hidden", BridgeFileTransferManager.sanitizeFileName(".hidden"))
        assertEquals("report.pdf", BridgeFileTransferManager.sanitizeFileName("report\u0000.pdf"))
        assertFalse(BridgeFileTransferManager.sanitizeFileName("..\\..\\evil.txt").contains("\\"))
    }

    @Test
    fun deriveAesKey_and_aesGcmRoundTrip_detectsTampering() {
        val key = BridgeFileTransferManager.deriveAesKey("sample-transfer-token")
        assertEquals("AES", key.algorithm)
        assertEquals(32, key.encoded.size) // 256-bit AES key

        val iv = ByteArray(12).also { SecureRandom().nextBytes(it) }
        val plaintext = "Bridge encrypted file chunk payload".toByteArray(Charsets.UTF_8)

        val encCipher = Cipher.getInstance("AES/GCM/NoPadding")
        encCipher.init(Cipher.ENCRYPT_MODE, key, GCMParameterSpec(128, iv))
        val ciphertext = encCipher.doFinal(plaintext)

        val decCipher = Cipher.getInstance("AES/GCM/NoPadding")
        decCipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
        assertArrayEquals(plaintext, decCipher.doFinal(ciphertext))

        // Flip a byte in ciphertext and ensure GCM tag verification rejects it
        val tampered = ciphertext.copyOf()
        tampered[0] = (tampered[0].toInt() xor 0xFF).toByte()
        val badCipher = Cipher.getInstance("AES/GCM/NoPadding")
        badCipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
        var threw = false
        try {
            badCipher.doFinal(tampered)
        } catch (_: AEADBadTagException) {
            threw = true
        }
        assertTrue("Expected AEADBadTagException on tampered ciphertext", threw)
    }

    @Test
    fun fileTransferHelpers_detectExecutablesAndOsMetadata() {
        assertTrue(BridgeFileTransferManager.isExecutable("app.APK"))
        assertTrue(BridgeFileTransferManager.isExecutable("run.sh"))
        assertTrue(BridgeFileTransferManager.isExecutable("setup.exe"))
        assertTrue(BridgeFileTransferManager.isExecutable("autorun.command"))
        assertTrue(BridgeFileTransferManager.isExecutable("payload.workflow"))
        assertTrue(BridgeFileTransferManager.isExecutable("script.scpt"))
        assertTrue(BridgeFileTransferManager.isExecutable("agent.py"))
        assertTrue(BridgeFileTransferManager.isExecutable("launcher.jar"))
        assertTrue(BridgeFileTransferManager.isExecutable("phish.webloc"))
        assertFalse(BridgeFileTransferManager.isExecutable("photo.jpg"))
        assertFalse(BridgeFileTransferManager.isExecutable("notes.pdf"))

        assertTrue(BridgeFileTransferManager.isIgnoredMetadata(".DS_Store"))
        assertTrue(BridgeFileTransferManager.isIgnoredMetadata("__MACOSX"))
        assertTrue(BridgeFileTransferManager.isIgnoredMetadata("._document.pdf"))
        assertFalse(BridgeFileTransferManager.isIgnoredMetadata("document.pdf"))

        assertEquals(
            "abedb85429f8107b6dbb1a10dd1ca078d232b7f52f1e8f621cfb5b23f613e34e",
            BridgeFileTransferManager.computeDataSocketAuth("sample-transfer-token", "tx_12345", 65536L)
        )
    }

    @Test
    fun bridgeSpeke_deterministicVectorMatchesMacOS_andRejectsInvalidGroupElements() {
        val code = "482910"
        val clientNonce = "00112233445566778899aabbccddeeff"
        val serverNonce = "ffeeddccbbaa99887766554433221100"

        val md = MessageDigest.getInstance("SHA-256")
        val clientScalar = BigInteger(1, md.digest("deterministic-client-scalar".toByteArray(Charsets.UTF_8)))
        val serverScalar = BigInteger(1, md.digest("deterministic-server-scalar".toByteArray(Charsets.UTF_8)))

        val clientKP = BridgeSpeke.generateKeyPair(code, clientNonce, clientScalar)
        val serverKP = BridgeSpeke.generateKeyPair(code, clientNonce, serverScalar)

        assertTrue(clientKP.publicHex.startsWith("1b4f3adc32b2cd3737115a7a07b5579d483b136f1784520dd2fd505aa2ec9b4f"))
        assertTrue(serverKP.publicHex.startsWith("3304c34f377eb869ab75eade3a1f7b8e117a73d6f380825895d60e4b0eb5496a"))

        val clientShared = BridgeSpeke.computeSharedSecret(serverKP.publicHex, clientKP.privateScalar)
        val serverShared = BridgeSpeke.computeSharedSecret(clientKP.publicHex, serverKP.privateScalar)
        assertNotNull(clientShared)
        assertEquals(clientShared, serverShared)
        assertTrue(clientShared!!.startsWith("129b5d17f6f0fb9fe3ae58cae7230fa8c4e1b0dfabf044c52005c6e3781f001f"))

        val material = BridgeSpeke.deriveSessionMaterial(
            sharedSecretHex = clientShared,
            pairingCode = code,
            clientNonce = clientNonce,
            serverNonce = serverNonce,
            clientPublicHex = clientKP.publicHex,
            serverPublicHex = serverKP.publicHex
        )
        assertEquals("b80392ad0780478b3bf87f5b61fd2f22a8359d25c7dee09bb93c52e57a690d52", material.clientProof)
        assertEquals("13e5e9de0452dc3611549979cea6eb3f9a5517f81f8273e85535abf06ed3fcf5", material.serverProof)

        // Wrong pairing code produces different proofs
        val wrongKP = BridgeSpeke.generateKeyPair("999999", clientNonce, clientScalar)
        val wrongShared = BridgeSpeke.computeSharedSecret(serverKP.publicHex, wrongKP.privateScalar)!!
        val wrongMaterial = BridgeSpeke.deriveSessionMaterial(
            sharedSecretHex = wrongShared,
            pairingCode = "999999",
            clientNonce = clientNonce,
            serverNonce = serverNonce,
            clientPublicHex = wrongKP.publicHex,
            serverPublicHex = serverKP.publicHex
        )
        assertNotEquals(material.clientProof, wrongMaterial.clientProof)

        // Reject trivial / invalid group elements (0, 1, p-1)
        assertNull(BridgeSpeke.computeSharedSecret("0".repeat(512), clientKP.privateScalar))
        assertNull(BridgeSpeke.computeSharedSecret("0".repeat(511) + "1", clientKP.privateScalar))
    }

    @Test
    fun bridgeSessionCipher_deterministicVectorMatchesMacOS_andEnforcesSeqAndAad() {
        val md = MessageDigest.getInstance("SHA-256")
        val testKey = SecretKeySpec(md.digest("test-session-key".toByteArray(Charsets.UTF_8)), "AES")
        val c2sKey = SecretKeySpec(md.digest("c2s-key".toByteArray(Charsets.UTF_8)), "AES")
        val s2cKey = SecretKeySpec(md.digest("s2c-key".toByteArray(Charsets.UTF_8)), "AES")

        val vecCipher = BridgeSessionCipher(
            sendKey = testKey,
            receiveKey = testKey,
            sendDirection = "c2s",
            receiveDirection = "c2s"
        )
        val salt = byteArrayOf(0xAA.toByte(), 0xBB.toByte(), 0xCC.toByte(), 0xDD.toByte())
        val sealedVec = vecCipher.seal("""{"type":"clip","text":"secret hello"}""", saltOverride = salt)
        val vecObj = JSONObject(sealedVec)
        assertEquals(
            "qrvM3QAAAAAAAAABj9S5pvE1dq/nFETBIMF65kliHlU9lp23sE7XgDN72AYSfHfaknczz+4/TmBF1LvejSdnHHs=",
            vecObj.optString("d")
        )
        assertEquals("""{"type":"clip","text":"secret hello"}""", vecCipher.open(vecObj))

        val clientCipher = BridgeSessionCipher(c2sKey, s2cKey, "c2s", "s2c")
        val serverCipher = BridgeSessionCipher(s2cKey, c2sKey, "s2c", "c2s")

        val frame1 = clientCipher.seal("""{"type":"clip","text":"one"}""")
        val frame2 = clientCipher.seal("""{"type":"clip","text":"two"}""")
        val obj1 = JSONObject(frame1)
        val obj2 = JSONObject(frame2)

        // Out-of-order frame (seq 2 before seq 1) must be rejected
        assertNull(serverCipher.open(obj2))
        // Expected seq 1 succeeds, then seq 2 succeeds
        assertEquals("""{"type":"clip","text":"one"}""", serverCipher.open(obj1))
        assertEquals("""{"type":"clip","text":"two"}""", serverCipher.open(obj2))
        // Replay of seq 1 must be rejected
        assertNull(serverCipher.open(obj1))
        // Reflection attack (feeding client's c2s frame back into client's s2c receiver) must fail
        val clientMirror = BridgeSessionCipher(c2sKey, c2sKey, "c2s", "s2c")
        assertNull(clientMirror.open(obj1))
    }

    @Test
    fun updateChecker_isNewerVersion_handlesSemVer() {
        assertTrue(UpdateChecker.isNewerVersion("1.3.2", "1.3.1"))
        assertTrue(UpdateChecker.isNewerVersion("v1.4.0", "1.3.1"))
        assertTrue(UpdateChecker.isNewerVersion("1.2", "1.1.1"))
        assertFalse(UpdateChecker.isNewerVersion("1.2.0", "1.2"))
        assertFalse(UpdateChecker.isNewerVersion("1.3.1", "1.3.1"))
        assertFalse(UpdateChecker.isNewerVersion("1.3.0", "1.3.1"))
    }

    @Test
    fun notificationModels_validateAndRoundTrip() {
        val notif = BridgeNotification(
            id = "notif_1",
            pkg = "com.example.chat",
            app = "Chat",
            title = "Alex",
            text = "Ping",
            actions = listOf(BridgeNotificationAction(id = 1, title = "Reply", hasInput = true))
        )
        val parsed = BridgeNotification.fromJson(JSONObject(notif.toPostJsonString()))
        assertNotNull(parsed)
        assertEquals("notif_1", parsed!!.id)
        assertEquals(1, parsed.actions.size)

        assertNull(NotificationActionRequest.fromJson(JSONObject("""{"id":"","actionId":0}""")))
        assertNull(NotificationDismissRequest.fromJson(JSONObject("""{"id":""}""")))
    }

    @Test
    fun deviceStatusMonitor_buildsBatteryStatusJson() {
        val json = JSONObject(
            DeviceStatusMonitor.buildDeviceStatusJson(
                DeviceStatusMonitor.BatterySnapshot(level = 45, isCharging = false)
            )
        )
        assertEquals("device_status", json.getString("type"))
        assertEquals(45, json.getInt("batteryLevel"))
        assertFalse(json.getBoolean("isCharging"))

        val chargingJson = JSONObject(
            DeviceStatusMonitor.buildDeviceStatusJson(
                DeviceStatusMonitor.BatterySnapshot(level = 20, isCharging = true)
            )
        )
        assertEquals(20, chargingJson.getInt("batteryLevel"))
        assertTrue(chargingJson.getBoolean("isCharging"))

        val fullJson = JSONObject(
            DeviceStatusMonitor.buildDeviceStatusJson(
                DeviceStatusMonitor.DeviceSnapshot(
                    batteryLevel = 72,
                    isCharging = false,
                    ringerMode = "vibrate",
                    isDndEnabled = true,
                    hasDndPermission = true,
                    isRingingPhone = true
                )
            )
        )
        assertEquals("device_status", fullJson.getString("type"))
        assertEquals(72, fullJson.getInt("batteryLevel"))
        assertFalse(fullJson.getBoolean("isCharging"))
        assertEquals("vibrate", fullJson.getString("ringerMode"))
        assertTrue(fullJson.getBoolean("isDndEnabled"))
        assertTrue(fullJson.getBoolean("hasDndPermission"))
        assertTrue(fullJson.getBoolean("isRingingPhone"))
    }

    @Test
    fun phoneMediaManager_buildsMediaStatusJson() {
        val activeJson = JSONObject(
            PhoneMediaManager.buildMediaStatusJson(
                PhoneMediaManager.MediaSnapshot(
                    isActive = true,
                    isPlaying = true,
                    title = "Surrender",
                    artist = "KIDPUNK",
                    album = "Surrender",
                    appName = "Spotify",
                    durationMs = 176000L,
                    positionMs = 28000L,
                    playbackSpeed = 1.0f,
                    volumeIndex = 10,
                    maxVolume = 15,
                    canSeek = true,
                    canSkipNext = true,
                    canSkipPrevious = false,
                    canControlVolume = true,
                    artworkHash = "abc123",
                    artworkBase64 = "ZmFrZQ=="
                )
            )
        )
        assertEquals("media_status", activeJson.getString("type"))
        assertTrue(activeJson.getBoolean("isActive"))
        assertTrue(activeJson.getBoolean("isPlaying"))
        assertEquals("Surrender", activeJson.getString("title"))
        assertEquals("KIDPUNK", activeJson.getString("artist"))
        assertEquals("Spotify", activeJson.getString("appName"))
        assertEquals(176000L, activeJson.getLong("durationMs"))
        assertEquals(28000L, activeJson.getLong("positionMs"))
        assertEquals(10, activeJson.getInt("volumeIndex"))
        assertEquals(15, activeJson.getInt("maxVolume"))
        assertTrue(activeJson.getBoolean("canSeek"))
        assertTrue(activeJson.getBoolean("canSkipNext"))
        assertFalse(activeJson.getBoolean("canSkipPrevious"))
        assertTrue(activeJson.getBoolean("canControlVolume"))
        assertEquals("ZmFrZQ==", activeJson.getString("artworkBase64"))

        val inactiveJson = JSONObject(
            PhoneMediaManager.buildMediaStatusJson(
                PhoneMediaManager.MediaSnapshot(
                    isActive = false,
                    volumeIndex = 4,
                    maxVolume = 15
                )
            )
        )
        assertFalse(inactiveJson.getBoolean("isActive"))
        assertFalse(inactiveJson.has("artworkBase64"))
        assertEquals(4, inactiveJson.getInt("volumeIndex"))
    }

    @Test
    fun phoneCallMonitor_buildsCallEventJson() {
        val ringingJson = JSONObject(
            PhoneCallMonitor.buildCallEventJson(
                callId = "call_key_1",
                state = "ringing",
                callerName = "Alex",
                appName = "Phone",
                canAnswer = true,
                canDecline = true,
                isMuted = false,
                iconBase64 = "aWNvbg=="
            )
        )
        assertEquals("call_event", ringingJson.getString("type"))
        assertEquals("call_key_1", ringingJson.getString("callId"))
        assertEquals("ringing", ringingJson.getString("state"))
        assertEquals("Alex", ringingJson.getString("callerName"))
        assertEquals("Phone", ringingJson.getString("appName"))
        assertTrue(ringingJson.getBoolean("canAnswer"))
        assertTrue(ringingJson.getBoolean("canDecline"))
        assertFalse(ringingJson.getBoolean("isMuted"))
        assertEquals("aWNvbg==", ringingJson.getString("icon"))

        val activeMutedJson = JSONObject(
            PhoneCallMonitor.buildCallEventJson(
                callId = "call_key_1",
                state = "active",
                callerName = "Alex",
                appName = "Phone",
                canAnswer = false,
                canDecline = true,
                isMuted = true,
                elapsedSeconds = 45,
                iconBase64 = null
            )
        )
        assertEquals("active", activeMutedJson.getString("state"))
        assertTrue(activeMutedJson.getBoolean("isMuted"))
        assertEquals(45, activeMutedJson.getInt("elapsedSeconds"))
        assertFalse(activeMutedJson.has("icon"))
    }

    @Test
    fun phoneCallMonitor_filtersGenericLabelsAndResolvesCallerAndAppName() {
        assertEquals("Phone", PhoneCallMonitor.normalizeCallAppName("com.samsung.android.incallui", "Call"))
        assertEquals("WhatsApp", PhoneCallMonitor.normalizeCallAppName("com.whatsapp", "WhatsApp"))

        assertTrue(PhoneCallMonitor.isGenericCallLabel("Call", "Phone"))
        assertTrue(PhoneCallMonitor.isGenericCallLabel("Incoming voice call...", "Phone"))
        assertTrue(PhoneCallMonitor.isGenericCallLabel("01:24", "Phone"))
        assertTrue(PhoneCallMonitor.isGenericCallLabel("Answer", "Phone"))
        assertFalse(PhoneCallMonitor.isGenericCallLabel("Sarah Connor", "Phone"))
        assertFalse(PhoneCallMonitor.isGenericCallLabel("+880 1712-345678", "Phone"))

        val resolved = PhoneCallMonitor.selectBestCallerName(
            candidates = listOf("Call", "Incoming call", "00:05", "Incoming call from Sarah Connor", "Answer"),
            appName = "Phone",
            previousCallerName = null,
            fallback = "Incoming Call"
        )
        assertEquals("Sarah Connor", resolved)

        val fallbackPrev = PhoneCallMonitor.selectBestCallerName(
            candidates = listOf("Call", "Ongoing call"),
            appName = "Phone",
            previousCallerName = "Alex",
            fallback = "Active Call"
        )
        assertEquals("Alex", fallbackPrev)
    }

    @Test
    fun phoneControlManager_generatesFindPhoneBeaconPcm() {
        val pcm = PhoneControlManager.generateFindPhoneBeaconPcm(sampleRate = 24000)
        assertEquals(30000, pcm.size)
        assertTrue(pcm.any { it.toInt() != 0 })
        assertEquals(0, pcm.last().toInt())
    }

    @Test
    fun macSystemStatus_parsesMacBookAndDesktopBatteriesAndBuildsControlJson() {
        val macBook = MacSystemStatus.fromJson(
            JSONObject()
                .put("type", "mac_status")
                .put("batteryPercent", 84)
                .put("isCharging", true)
                .put("isMuted", false)
                .put("volumePercent", 65)
                .put("canToggleMute", true)
                .put("canControlVolume", true)
        )
        assertEquals(84, macBook.batteryPercent)
        assertTrue(macBook.isCharging)
        assertFalse(macBook.isMuted)
        assertEquals(65, macBook.volumePercent)

        val desktopMac = MacSystemStatus.fromJson(
            JSONObject()
                .put("type", "mac_status")
                .put("isCharging", false)
                .put("isMuted", true)
                .put("volumePercent", 0)
        )
        assertNull(desktopMac.batteryPercent)
        assertTrue(desktopMac.isMuted)

        val toggleCmd = JSONObject(MacSystemStatus.buildMacControlJson(action = "toggle_mute"))
        assertEquals("mac_control", toggleCmd.getString("type"))
        assertEquals("toggle_mute", toggleCmd.getString("action"))
    }

    @Test
    fun macMediaStatus_parsesReusesArtworkInterpolatesAndBuildsActionJson() {
        val first = MacMediaStatus.fromJson(
            JSONObject()
                .put("type", "mac_media_status")
                .put("isActive", true)
                .put("isPlaying", true)
                .put("title", "Midnight City")
                .put("artist", "M83")
                .put("appName", "Spotify")
                .put("durationMs", 243000L)
                .put("positionMs", 40000L)
                .put("playbackSpeed", 1.0)
                .put("canSeek", true)
                .put("canSkipNext", true)
                .put("canSkipPrevious", true)
                .put("artworkHash", "hash_m83")
                .put("artworkBase64", "AQID"),
            previous = null,
            receivedAtElapsedMs = 1000L
        )
        assertTrue(first.isActive)
        assertEquals("AQID", first.artworkBase64)
        assertEquals(45000L, first.estimatedPositionMs(6000L))
        assertEquals("1:05", MacMediaStatus.formatTimeMs(65000L))

        val followUp = MacMediaStatus.fromJson(
            JSONObject()
                .put("type", "mac_media_status")
                .put("isActive", true)
                .put("isPlaying", false)
                .put("title", "Midnight City")
                .put("appName", "Spotify")
                .put("durationMs", 243000L)
                .put("positionMs", 50000L)
                .put("canSeek", true)
                .put("artworkHash", "hash_m83"),
            previous = first,
            receivedAtElapsedMs = 8000L
        )
        assertEquals("AQID", followUp.artworkBase64)
        assertEquals(50000L, followUp.estimatedPositionMs(20000L))

        val seekCmd = JSONObject(MacMediaStatus.buildMediaActionJson(action = "seek", positionMs = 90000L))
        assertEquals("mac_media_action", seekCmd.getString("type"))
        assertEquals("seek", seekCmd.getString("action"))
        assertEquals(90000L, seekCmd.getLong("positionMs"))
    }

    @Test
    fun phoneMirrorProtocol_handshakeHeadersGeometryAndCoordinates() {
        val token = "ab".repeat(32)
        val expectedProof = PhoneMirrorProtocol.computeStreamAuthProof(token, width = 720, height = 1280, rotation = 2)
        assertEquals(64, expectedProof.length)
        assertNotEquals(token, expectedProof)

        val hs = PhoneMirrorProtocol.buildHandshake(token, width = 720, height = 1280, rotation = 2)
        assertEquals(PhoneMirrorProtocol.HANDSHAKE_BYTES, hs.size)
        assertEquals(expectedProof, String(hs.copyOfRange(0, 64), Charsets.US_ASCII))
        assertEquals(0x02, hs[64].toInt() and 0xFF)
        assertEquals(0xD0, hs[65].toInt() and 0xFF)
        assertEquals(0x05, hs[66].toInt() and 0xFF)
        assertEquals(0x00, hs[67].toInt() and 0xFF)
        assertEquals(0x02, hs[68].toInt() and 0xFF)

        // AES-256-GCM stream encryption round-trip, tamper rejection, wrong key & replay/seq mismatch
        val sender = PhoneMirrorStreamCipher(token)
        val receiver = PhoneMirrorStreamCipher(token)
        val sampleNalu = byteArrayOf(0x00, 0x00, 0x00, 0x01, 0x65, 0x88.toByte(), 0x84.toByte())
        val enc0 = sender.seal(PhoneMirrorProtocol.PACKET_TYPE_FRAME, PhoneMirrorProtocol.FLAG_KEYFRAME, 123_456L, sampleNalu)
        assertEquals(sampleNalu.size + 28, enc0.size)
        assertTrue(sampleNalu.contentEquals(receiver.open(PhoneMirrorProtocol.PACKET_TYPE_FRAME, PhoneMirrorProtocol.FLAG_KEYFRAME, 123_456L, enc0)))

        // Replay of seq 0 must fail at seq 1
        assertNull(receiver.open(PhoneMirrorProtocol.PACKET_TYPE_FRAME, PhoneMirrorProtocol.FLAG_KEYFRAME, 123_456L, enc0))

        // Tampered ciphertext/tag must fail
        val enc1 = sender.seal(PhoneMirrorProtocol.PACKET_TYPE_CONFIG, PhoneMirrorProtocol.FLAG_NONE, 0L, byteArrayOf(1, 2, 3, 4))
        val tampered = enc1.copyOf().also { it[it.size - 1] = (it[it.size - 1].toInt() xor 0xFF).toByte() }
        assertNull(receiver.open(PhoneMirrorProtocol.PACKET_TYPE_CONFIG, PhoneMirrorProtocol.FLAG_NONE, 0L, tampered))

        // Wrong token must fail even at valid seq 0
        val wrongReceiver = PhoneMirrorStreamCipher("cd".repeat(32))
        val freshSender = PhoneMirrorStreamCipher(token)
        val encFresh = freshSender.seal(PhoneMirrorProtocol.PACKET_TYPE_FRAME, PhoneMirrorProtocol.FLAG_NONE, 55L, sampleNalu)
        assertNull(wrongReceiver.open(PhoneMirrorProtocol.PACKET_TYPE_FRAME, PhoneMirrorProtocol.FLAG_NONE, 55L, encFresh))

        val hdr = PhoneMirrorProtocol.buildPacketHeader(
            type = PhoneMirrorProtocol.PACKET_TYPE_FRAME,
            flags = PhoneMirrorProtocol.FLAG_KEYFRAME,
            ptsUs = 1_000_000L,
            payloadLength = 4096
        )
        assertEquals(PhoneMirrorProtocol.HEADER_BYTES, hdr.size)
        assertEquals(0x02, hdr[0].toInt() and 0xFF)
        assertEquals(0x01, hdr[1].toInt() and 0xFF)
        assertEquals(0x10, hdr[12].toInt() and 0xFF)
        assertEquals(0x00, hdr[13].toInt() and 0xFF)

        val (sw, sh) = PhoneMirrorProtocol.computeStreamDimensions(1080, 2400, maxDimension = 1280)
        assertTrue(sw % 16 == 0 && sh % 16 == 0)
        assertEquals(1280, sh)
        assertEquals(576, sw)

        val (px, py) = PhoneMirrorProtocol.denormalizePoint(1.5f, -0.2f, 1080, 2400)
        assertEquals(1079f, px, 0.01f)
        assertEquals(0f, py, 0.01f)
    }

    @Test
    fun phoneMirrorCommands_parseControlAndInputJson() {
        val validToken = "cd".repeat(32)
        val reqStart = PhoneMirrorProtocol.parseControlCommand(
            JSONObject()
                .put("type", "mirror_control")
                .put("action", "request_start")
                .put("port", 51234)
                .put("token", validToken)
                .put("maxDimension", 1280)
                .put("bitRate", 5_000_000)
                .put("fps", 60)
        )
        assertTrue(reqStart is MirrorControlCommand.RequestStart)
        assertEquals(51234, (reqStart as MirrorControlCommand.RequestStart).offer.port)

        // Reject malformed token or invalid port
        assertNull(
            PhoneMirrorProtocol.parseControlCommand(
                JSONObject().put("action", "request_start").put("port", 80).put("token", validToken)
            )
        )
        assertNull(
            PhoneMirrorProtocol.parseControlCommand(
                JSONObject().put("action", "request_start").put("port", 51234).put("token", "short")
            )
        )

        val swipe = PhoneMirrorProtocol.parseInputCommand(
            JSONObject()
                .put("action", "swipe")
                .put("startXNorm", 0.5)
                .put("startYNorm", 0.8)
                .put("endXNorm", 0.5)
                .put("endYNorm", 0.2)
                .put("durationMs", 250)
        )
        assertTrue(swipe is MirrorInputCommand.Swipe)
        assertEquals(250L, (swipe as MirrorInputCommand.Swipe).durationMs)

        val global = PhoneMirrorProtocol.parseInputCommand(
            JSONObject().put("action", "global").put("globalAction", "home")
        )
        assertEquals(MirrorInputCommand.GlobalAction("home"), global)

        val setDimTrue = PhoneMirrorProtocol.parseControlCommand(
            JSONObject().put("action", "set_dim").put("dimmed", true)
        )
        assertEquals(MirrorControlCommand.SetDim(true), setDimTrue)
        val setDimFalse = PhoneMirrorProtocol.parseControlCommand(
            JSONObject().put("action", "set_dim").put("dimmed", false)
        )
        assertEquals(MirrorControlCommand.SetDim(false), setDimFalse)

        val copyKey = PhoneMirrorProtocol.parseInputCommand(
            JSONObject().put("action", "key").put("keyAction", "copy")
        )
        assertEquals(MirrorInputCommand.KeyAction("copy"), copyKey)
    }

    @Test
    fun clipboardSyncDetection_matchesCopyKeywordsViewIdsAndSystemClipboardOverlay() {
        assertTrue(ClipboardSyncAccessibilityService.isCopyOrCutKeyword("Copy"))
        assertTrue(ClipboardSyncAccessibilityService.isCopyOrCutKeyword("Copy link"))
        assertTrue(ClipboardSyncAccessibilityService.isCopyOrCutKeyword("Cut"))
        assertTrue(ClipboardSyncAccessibilityService.isCopyOrCutKeyword("Copied to clipboard"))
        assertTrue(ClipboardSyncAccessibilityService.isCopyOrCutKeyword("কপি"))
        assertFalse(ClipboardSyncAccessibilityService.isCopyOrCutKeyword("Copyright 2026"))
        assertFalse(ClipboardSyncAccessibilityService.isCopyOrCutKeyword("Select all"))

        assertTrue(ClipboardSyncAccessibilityService.isCopyRelatedViewId("com.samsung.android.honeyboard:id/clipboard_btn"))
        assertTrue(ClipboardSyncAccessibilityService.isCopyRelatedViewId("android:id/floating_toolbar_menu_item_text"))
        assertTrue(ClipboardSyncAccessibilityService.isCopyRelatedViewId("com.android.chrome:id/copy_button"))
        assertFalse(ClipboardSyncAccessibilityService.isCopyRelatedViewId("com.whatsapp:id/send"))

        assertTrue(
            ClipboardSyncAccessibilityService.isSystemClipboardOverlayEvent(
                pkg = "com.android.systemui",
                className = "com.android.systemui.clipboardoverlay.ClipboardOverlayView",
                text = "",
                contentDesc = "",
                viewId = "com.android.systemui:id/clipboard_preview"
            )
        )
        assertTrue(
            ClipboardSyncAccessibilityService.isSystemClipboardOverlayEvent(
                pkg = "com.whatsapp",
                className = "android.widget.TextView",
                text = "Message copied",
                contentDesc = "",
                viewId = ""
            )
        )
        assertFalse(
            ClipboardSyncAccessibilityService.isSystemClipboardOverlayEvent(
                pkg = "com.whatsapp",
                className = "android.widget.TextView",
                text = "Hey, check out this long message about nothing related",
                contentDesc = "",
                viewId = ""
            )
        )
    }

    @Test
    fun bonjourAddressSelection_prefersPrivateIpv4AndFallsBackToLocalIpv6() {
        // When IPv6 appears before IPv4 (common on Android 14+ mDNS), prefer private IPv4
        val mixed = listOf("fe80::1%wlan0", "8.8.8.8", "192.168.1.42")
        assertEquals("192.168.1.42", NetworkSyncClient.selectPreferredHostString(mixed))

        val mixedAddrs = listOf(
            InetAddress.getByName("fe80::1"),
            InetAddress.getByName("1.1.1.1"),
            InetAddress.getByName("10.0.0.25")
        )
        assertEquals("10.0.0.25", NetworkSyncClient.selectPreferredAddress(mixedAddrs))

        // When only local/private IPv6 is returned, accept it instead of stalling forever on "Connecting"
        val ipv6Only = listOf("8.8.8.8", "fe80::1234:5678%wlan0")
        assertEquals("fe80::1234:5678%wlan0", NetworkSyncClient.selectPreferredHostString(ipv6Only))

        // Public-only addresses must always be rejected
        val publicOnly = listOf("8.8.8.8", "2001:4860:4860::8888", null, "")
        assertNull(NetworkSyncClient.selectPreferredHostString(publicOnly))
    }

    @Test
    fun reconnectBackoff_growsThenCapsAtOneMinute() {
        assertEquals(1_500L, NetworkSyncClient.computeReconnectDelayMs(0))
        assertEquals(1_500L, NetworkSyncClient.computeReconnectDelayMs(1))
        assertEquals(3_000L, NetworkSyncClient.computeReconnectDelayMs(2))
        assertEquals(5_000L, NetworkSyncClient.computeReconnectDelayMs(3))
        assertEquals(10_000L, NetworkSyncClient.computeReconnectDelayMs(4))
        assertEquals(20_000L, NetworkSyncClient.computeReconnectDelayMs(5))
        assertEquals(30_000L, NetworkSyncClient.computeReconnectDelayMs(6))
        assertEquals(60_000L, NetworkSyncClient.computeReconnectDelayMs(7))
        assertEquals(60_000L, NetworkSyncClient.computeReconnectDelayMs(500))
    }

    @Test
    fun reconnect_pausesAfterMaxAttempts_andActiveWindowStaysBounded() {
        assertFalse(NetworkSyncClient.shouldPauseReconnect(0))
        assertFalse(NetworkSyncClient.shouldPauseReconnect(NetworkSyncClient.MAX_ACTIVE_RECONNECT_ATTEMPTS - 1))
        assertTrue(NetworkSyncClient.shouldPauseReconnect(NetworkSyncClient.MAX_ACTIVE_RECONNECT_ATTEMPTS))

        // Total active retry time before pausing should be minutes, not hours.
        val totalMs = (1..NetworkSyncClient.MAX_ACTIVE_RECONNECT_ATTEMPTS).sumOf { NetworkSyncClient.computeReconnectDelayMs(it) }
        assertTrue("active window was ${totalMs}ms", totalMs in 3 * 60_000L..10 * 60_000L)
        // While paused we probe at most ~12x per hour (previously ~720 attempts/hour).
        assertTrue(NetworkSyncClient.IDLE_PROBE_INTERVAL_MS >= 5 * 60_000L)
    }

    @Test
    fun macAlertThrottle_dropsRepeatsWithinWindow_andCapsBursts() {
        val throttle = BridgeNotificationManager.MacAlertThrottle(duplicateWindowMs = 600_000L, maxPerMinute = 3)
        val t0 = 1_000_000L
        assertTrue(throttle.shouldPost("Featured", "Featured", "Photos will appear here when they are featured", t0))
        // Same widget text re-scanned over and over -> suppressed (this was the spam in the screenshot)
        for (i in 1..20) {
            assertFalse(throttle.shouldPost("Featured", "Featured", "Photos will appear here when they are featured", t0 + i * 1_000L))
        }
        // Case/whitespace differences are the same alert
        assertFalse(throttle.shouldPost(" featured", "FEATURED ", "photos will appear here when they are featured", t0 + 30_000L))
        // Distinct alerts are allowed up to the per-minute cap
        assertTrue(throttle.shouldPost("Mail", "Alex", "Hi", t0 + 31_000L))
        assertTrue(throttle.shouldPost("Mail", "Sam", "Yo", t0 + 32_000L))
        assertFalse(throttle.shouldPost("Mail", "Kim", "Hey", t0 + 33_000L))
        // After a minute the cap resets
        assertTrue(throttle.shouldPost("Mail", "Kim", "Hey", t0 + 95_000L))
    }

    @Test
    fun repeatedMacImage_isIgnoredWithinWindow() {
        val h = "img-" + System.nanoTime()
        val t0 = 10_000_000L
        assertFalse(ClipboardSyncManager.isRecentlyReceivedImage(h, t0))
        assertTrue(ClipboardSyncManager.isRecentlyReceivedImage(h, t0 + 500L))
        assertTrue(ClipboardSyncManager.isRecentlyReceivedImage(h, t0 + 60_000L))
        assertFalse(ClipboardSyncManager.isRecentlyReceivedImage(h, t0 + 60_000L + 2 * 60_000L))
    }

    @Test
    fun deviceCredential_validationAndHelloCarriesOnlyTheId() {
        val id = "0123456789abcdef0123456789abcdef"
        val secret = "ab".repeat(32)
        assertTrue(BridgePrefs.isValidCredential(id, secret))
        assertFalse(BridgePrefs.isValidCredential(id.uppercase(), secret))
        assertFalse(BridgePrefs.isValidCredential("../../x", secret))
        assertFalse(BridgePrefs.isValidCredential(id, "123456"))

        val hello = ClipboardPayload(type = "hello", text = "nonce", data = "pub", deviceId = id, caps = "device_keys")
        val json = JSONObject(hello.toJsonString())
        assertEquals(id, json.getString("deviceId"))
        assertEquals("device_keys", json.getString("caps"))
        assertFalse("secret must never be sent", hello.toJsonString().contains(secret))
        assertEquals(id, ClipboardPayload.fromJsonString(hello.toJsonString())?.deviceId)
        assertNull(ClipboardPayload.fromJsonString(ClipboardPayload(type = "hello").toJsonString())?.deviceId)
    }

    @Test
    fun outgoingShareUris_rejectFileSchemeAndBridgeOwnProviders() {
        val pkg = "com.link.clipboardsync"
        assertTrue(BridgeFileTransferManager.isSafeOutgoingUri("content", "com.android.providers.media.documents", pkg))
        assertTrue(BridgeFileTransferManager.isSafeOutgoingUri("content", "media", pkg))

        assertFalse(BridgeFileTransferManager.isSafeOutgoingUri("file", null, pkg))
        assertFalse(BridgeFileTransferManager.isSafeOutgoingUri("FILE", "", pkg))
        assertFalse(BridgeFileTransferManager.isSafeOutgoingUri("content", "com.link.clipboardsync.fileprovider", pkg))
        assertFalse(BridgeFileTransferManager.isSafeOutgoingUri("content", "com.link.clipboardsync.clipboardprovider", pkg))
        assertFalse(BridgeFileTransferManager.isSafeOutgoingUri("content", "COM.LINK.CLIPBOARDSYNC", pkg))
        assertFalse(BridgeFileTransferManager.isSafeOutgoingUri("content", null, pkg))
        assertFalse(BridgeFileTransferManager.isSafeOutgoingUri("http", "example.com", pkg))
    }

    @Test
    fun incomingOffers_foldersAndExecutablesNeverAutoAccept_resumeOnlyForAccepted() {
        fun auto(resume: Boolean, accepted: Boolean, enabled: Boolean, folder: Boolean, name: String) =
            BridgeFileTransferManager.shouldAutoAcceptOffer(resume, accepted, enabled, folder, name)

        assertTrue(auto(resume = false, accepted = false, enabled = true, folder = false, name = "photo.jpg"))
        assertFalse(auto(resume = false, accepted = false, enabled = false, folder = false, name = "photo.jpg"))
        assertFalse(auto(resume = false, accepted = false, enabled = true, folder = true, name = "Stuff.zip"))
        assertFalse(auto(resume = false, accepted = false, enabled = true, folder = false, name = "evil.apk"))
        assertFalse(auto(resume = false, accepted = false, enabled = true, folder = false, name = "Run.TERMINAL"))
        // Previously "resume": true bypassed both the setting and the executable guard
        assertFalse(auto(resume = true, accepted = false, enabled = false, folder = false, name = "evil.apk"))
        assertFalse(auto(resume = true, accepted = false, enabled = true, folder = true, name = "Stuff.zip"))
        // Genuine resume of something the user already accepted continues without a prompt
        assertTrue(auto(resume = true, accepted = true, enabled = false, folder = false, name = "big.mov"))
    }
}
