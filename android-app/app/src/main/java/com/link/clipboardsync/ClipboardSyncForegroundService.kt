package com.link.clipboardsync

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Base64
import android.util.Log
import androidx.core.app.NotificationCompat

/**
 * connectedDevice foreground service: keeps the socket to the Mac alive while the app
 * is in the background (prevents Samsung FreecessController from freezing the process)
 * and writes incoming Mac clipboard text into the Android clipboard.
 */
class ClipboardSyncForegroundService : Service(), NetworkSyncClient.SyncListener {

    companion object {
        private const val TAG = "ClipboardSyncFGService"
        private const val NOTIFICATION_ID = 101
        private const val CHANNEL_ID = "bridge_connection"
        private const val CLIPBOARD_HEALTH_CHANNEL_ID = "bridge_clipboard_health"
        private const val CLIPBOARD_HEALTH_NOTIFICATION_ID = 102
        private const val CLIPBOARD_HEALTH_CHECK_MS = 30_000L

        @Volatile
        var isRunning = false
            private set

        fun start(context: Context) {
            val intent = Intent(context, ClipboardSyncForegroundService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to start foreground service: ${e.message}")
            }
        }
    }

    private lateinit var clipboardManager: ClipboardManager
    private var wifiLock: WifiManager.WifiLock? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var clipboardWarningShown = false
    private val clipboardHealthCheck = object : Runnable {
        override fun run() {
            checkClipboardCaptureHealth()
            mainHandler.postDelayed(this, CLIPBOARD_HEALTH_CHECK_MS)
        }
    }

    /**
     * Android silently unbinds (and on many OEMs disables) an app's accessibility service when the
     * app is force-stopped — Samsung Device care, MIUI cleaner, crash loops. The connection then
     * comes back via the notification listener, so Mac→phone keeps working while phone→Mac
     * clipboard is dead with no visible error. Tell the user once per occurrence.
     */
    private fun checkClipboardCaptureHealth() {
        val connected = ClipboardSyncManager.networkClient?.isConnected() == true
        val captureRunning = ClipboardSyncAccessibilityService.isServiceRunning()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!BridgePrefs.isPaired(this) || captureRunning) {
            if (clipboardWarningShown) {
                nm.cancel(CLIPBOARD_HEALTH_NOTIFICATION_ID)
                clipboardWarningShown = false
            }
            return
        }
        if (!connected || clipboardWarningShown) return
        clipboardWarningShown = true
        try {
            val openSettings = PendingIntent.getActivity(
                this, 21,
                Intent(android.provider.Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            val text = "Android turned off Bridge's Background Clipboard Service, so copies on this phone " +
                "won't reach your Mac. Tap to turn it back on (Installed apps → Bridge). " +
                "Or use the \"Send clipboard to Mac\" Quick Settings tile."
            val notification = NotificationCompat.Builder(this, CLIPBOARD_HEALTH_CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle("Phone → Mac clipboard is off")
                .setContentText("Tap to turn Background Clipboard Service back on")
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setContentIntent(openSettings)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .build()
            nm.notify(CLIPBOARD_HEALTH_NOTIFICATION_ID, notification)
        } catch (e: Exception) {
            Log.w(TAG, "Could not post clipboard health notification: ${e.message}")
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        isRunning = true
        clipboardManager = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager

        startForegroundWithNotification(initialStatus())

        // High-performance Wi-Fi lock so the radio doesn't drop the idle socket
        try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            @Suppress("DEPRECATION")
            wifiLock = wm.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "Bridge::WifiLock").apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not acquire WifiLock: ${e.message}")
        }

        ClipboardSyncManager.init(this)
        ClipboardSyncManager.networkClient?.addListener(this)
        DeviceStatusMonitor.register(this)
        BridgeNotificationManager.init(this)
        UpdateChecker.startPeriodicChecks(this)
        mainHandler.postDelayed(clipboardHealthCheck, CLIPBOARD_HEALTH_CHECK_MS)
        mainHandler.postDelayed(startupStatusRefresh, 1_500L)
        mainHandler.postDelayed(startupStatusRefresh, 5_000L)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

    private fun initialStatus(): String =
        if (BridgePrefs.isPaired(this)) "Connecting to ${BridgePrefs.macName(this) ?: "Mac"}…"
        else "Not paired — open Bridge to connect your Mac"

    private fun startForegroundWithNotification(statusText: String) {
        createNotificationChannel()
        val notification = buildNotification(statusText)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MANIFEST)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed startForeground: ${e.message}", e)
        }
    }

    private fun updateNotification(statusText: String) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(NOTIFICATION_ID, buildNotification(statusText))
        } catch (ignored: Exception) {}
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(CHANNEL_ID, "Connection", NotificationManager.IMPORTANCE_MIN).apply {
                description = "Keeps Bridge connected to your Mac in the background"
                setShowBadge(false)
            }
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.createNotificationChannel(channel)
            nm.createNotificationChannel(
                NotificationChannel(CLIPBOARD_HEALTH_CHANNEL_ID, "Clipboard sync status", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Warns when Android has turned off phone → Mac clipboard capture"
                    setShowBadge(false)
                }
            )
        }
    }

    private fun buildNotification(statusText: String): Notification {
        val pApp = PendingIntent.getActivity(
            this, 20, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Bridge")
            .setContentText(statusText)
            .setOngoing(true)
            .setSilent(true)
            .setContentIntent(pApp)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .build()
    }

    override fun onConnectionStatusChanged(isConnected: Boolean, host: String?) {
        mainHandler.post { updateNotification(statusTextFor(isConnected)) }
    }

    private fun statusTextFor(isConnected: Boolean): String {
        val name = BridgePrefs.macName(this) ?: "Mac"
        val client = ClipboardSyncManager.networkClient
        return when {
            !BridgePrefs.isPaired(this) && !isConnected -> initialStatus()
            isConnected -> "Connected with $name"
            client?.isReconnectPaused() == true -> "$name not reachable · tap to reconnect"
            client?.isActivelyConnecting() == true -> "Reconnecting to $name…"
            else -> "Disconnected from $name"
        }
    }

    /**
     * startForeground() posts its notification asynchronously through the system, so a very fast
     * connect (tens of ms after an app update/restart) could be overwritten by the initial
     * "Connecting…" text, which then stuck until the next state change. Re-assert the real state.
     */
    private val startupStatusRefresh = Runnable {
        updateNotification(statusTextFor(ClipboardSyncManager.networkClient?.isConnected() == true))
    }

    override fun onPairingResult(accepted: Boolean, macName: String?) {
        if (accepted) {
            BridgePrefs.markPaired(this, macName)
            mainHandler.post {
                val name = BridgePrefs.macName(this) ?: "Mac"
                if (ClipboardSyncManager.networkClient?.isConnected() == true) {
                    updateNotification("Connected with $name")
                }
            }
        }
    }

    override fun onRemoteUnpair() {
        mainHandler.post {
            updateNotification(initialStatus())
        }
    }

    override fun onConnectionFailed(consecutiveFailures: Int) {
        if (consecutiveFailures >= 2 && ClipboardSyncManager.networkClient?.isReconnectPaused() != true) {
            mainHandler.post {
                updateNotification("Cannot reach Mac: check that both are on same Wi-Fi")
            }
        }
    }

    override fun onPayloadReceived(payload: ClipboardPayload) {
        when (payload.type) {
            "clip" -> {
                val text = payload.text
                if (text.isEmpty()) return
                val hash = payload.hash.ifEmpty { ClipboardPayload.computeSHA256(text) }

                if (hash == ClipboardSyncManager.lastSentHash || hash == ClipboardSyncManager.lastReceivedHash) {
                    return
                }

                mainHandler.post {
                    try {
                        ClipboardSyncManager.lastReceivedHash = hash
                        ClipboardSyncManager.lastSentHash = ""
                        ClipboardSyncManager.lastInternalMutationAtMs = System.currentTimeMillis()
                        ClipboardSyncManager.isInternalMutation = false
                        clipboardManager.setPrimaryClip(ClipData.newPlainText("Bridge", text))
                        ClipboardSyncManager.recordHistory(text, outgoing = false)
                        Log.d(TAG, "Injected remote clipboard into Android (${text.length} chars, hash: ${hash.take(8)})")
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to set clipboard: ${e.message}", e)
                        ClipboardSyncManager.isInternalMutation = false
                    }
                }
            }

            "image" -> {
                val base64Data = payload.data ?: return
                if (base64Data.length > 25 * 1024 * 1024) return
                try {
                    val bytes = Base64.decode(base64Data, Base64.DEFAULT)
                    if (bytes.isEmpty()) return
                    val hash = payload.hash.ifEmpty { ClipboardPayload.computeSHA256(bytes) }

                    if (hash == ClipboardSyncManager.lastSentHash || hash == ClipboardSyncManager.lastReceivedHash) {
                        return
                    }
                    if (ClipboardSyncManager.isRecentlyReceivedImage(hash)) {
                        Log.d(TAG, "Ignoring repeated Mac image (${hash.take(8)}) so it doesn't overwrite newer clipboard text")
                        return
                    }

                    val mime = payload.mime ?: "image/jpeg"
                    val imageUri = ClipboardImageProvider.saveImageAndGetUri(this, bytes, mime) ?: return

                    mainHandler.post {
                        try {
                            ClipboardSyncManager.lastReceivedHash = hash
                            ClipboardSyncManager.lastSentHash = ""
                            ClipboardSyncManager.lastRawImageHash = hash
                            ClipboardSyncManager.lastInternalMutationAtMs = System.currentTimeMillis()
                            ClipboardSyncManager.isInternalMutation = false
                            val clipData = ClipData.newUri(contentResolver, "Bridge Image", imageUri)
                            clipboardManager.setPrimaryClip(clipData)
                            ClipboardSyncManager.recordHistory("[Image]", outgoing = false)
                            Log.d(TAG, "Injected remote image into Android (${bytes.size / 1024} KB, hash=${hash.take(8)})")
                        } catch (e: Exception) {
                            Log.e(TAG, "Failed to set image clipboard: ${e.message}", e)
                            ClipboardSyncManager.isInternalMutation = false
                        }
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Failed to decode incoming image payload: ${e.message}", e)
                }
            }
        }
    }

    override fun onNotificationPayloadReceived(jsonString: String) {
        BridgeNotificationManager.handleIncomingPayload(this, jsonString)
    }

    override fun onDestroy() {
        super.onDestroy()
        isRunning = false
        mainHandler.removeCallbacks(clipboardHealthCheck)
        mainHandler.removeCallbacks(startupStatusRefresh)
        try { wifiLock?.release() } catch (ignored: Exception) {}
        PhoneControlManager.stopRinging(this)
        DeviceStatusMonitor.unregister(this)
        ClipboardSyncManager.networkClient?.removeListener(this)
    }
}
