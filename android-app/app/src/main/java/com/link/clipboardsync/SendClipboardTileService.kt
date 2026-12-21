package com.link.clipboardsync

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log

/**
 * Quick Settings tile: "Send clipboard to Mac".
 *
 * Works WITHOUT the Accessibility service: tapping the tile briefly opens the invisible
 * [ClipboardReaderActivity], which (being in the foreground) may read the clipboard on
 * Android 10+ and sends it to the Mac. Lets people who keep Accessibility off — e.g. because
 * a banking app refuses to run while a sideloaded accessibility service is enabled — still sync.
 */
class SendClipboardTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        qsTile?.apply {
            state = if (BridgePrefs.isPaired(this@SendClipboardTileService)) Tile.STATE_INACTIVE else Tile.STATE_UNAVAILABLE
            updateTile()
        }
    }

    override fun onClick() {
        super.onClick()
        if (!BridgePrefs.isPaired(this)) return
        if (isLocked) {
            unlockAndRun { launchReader() }
        } else {
            launchReader()
        }
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun launchReader() {
        val intent = Intent(this, ClipboardReaderActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                val pi = PendingIntent.getActivity(
                    this, 41, intent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                startActivityAndCollapse(pi)
            } else {
                @Suppress("DEPRECATION")
                startActivityAndCollapse(intent)
            }
        } catch (e: Exception) {
            Log.w("SendClipboardTile", "Could not launch clipboard reader: ${e.message}")
        }
    }
}
