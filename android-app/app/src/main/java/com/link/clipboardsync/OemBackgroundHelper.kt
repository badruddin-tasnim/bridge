package com.link.clipboardsync

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import androidx.appcompat.app.AlertDialog

/**
 * Xiaomi / Redmi / POCO (MIUI & HyperOS) block two things Bridge relies on by default:
 *
 *  1. **Autostart** – without it MIUI kills the foreground + accessibility services in the
 *     background, so the link drops and clipboard capture silently stops.
 *  2. **"Display pop-up windows while running in the background"** – phone→Mac clipboard
 *     sync opens an invisible 1-frame activity to read the clipboard (Android 10+ rule);
 *     MIUI blocks that launch unless this permission is granted.
 *
 * Neither state can be read reliably by apps, so we guide the user once with direct links.
 */
object OemBackgroundHelper {
    private const val TAG = "OemBackgroundHelper"
    private const val PREFS = "ClipboardSyncPrefs"
    private const val KEY_XIAOMI_GUIDE_DONE = "xiaomi_background_guide_done"

    fun isXiaomiFamily(): Boolean {
        val brand = "${Build.MANUFACTURER} ${Build.BRAND}".lowercase()
        return brand.contains("xiaomi") || brand.contains("redmi") || brand.contains("poco")
    }

    @Volatile private var shownThisProcess = false

    fun shouldShowXiaomiGuide(context: Context): Boolean =
        !shownThisProcess &&
            isXiaomiFamily() &&
            BridgePrefs.isPaired(context) &&
            !context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_XIAOMI_GUIDE_DONE, false)

    private fun markGuideDone(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_XIAOMI_GUIDE_DONE, true).apply()
    }

    fun showXiaomiGuide(activity: Activity) {
        if (activity.isFinishing) return
        shownThisProcess = true
        AlertDialog.Builder(activity)
            .setTitle("Keep Bridge running on Xiaomi")
            .setMessage(
                "Xiaomi phones stop background apps aggressively. For reliable connection and " +
                    "phone → Mac clipboard sync, please turn on:\n\n" +
                    "1. Autostart → Bridge: ON\n" +
                    "2. Other permissions → \"Display pop-up windows while running in the background\": Allow\n\n" +
                    "Also set Battery saver → Bridge → No restrictions."
            )
            .setPositiveButton("Open Autostart") { _, _ ->
                openAutostartSettings(activity)
            }
            .setNeutralButton("Other permissions") { _, _ ->
                openAppPermissionEditor(activity)
            }
            .setNegativeButton("Done") { _, _ ->
                markGuideDone(activity)
            }
            .show()
    }

    fun openAutostartSettings(context: Context) {
        val candidates = listOf(
            ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"),
            ComponentName("com.miui.securitycenter", "com.miui.powercenter.autostart.AutoStartManagementActivity")
        )
        for (component in candidates) {
            if (tryStart(context, Intent().setComponent(component))) return
        }
        openAppDetails(context)
    }

    fun openAppPermissionEditor(context: Context) {
        val editor = Intent("miui.intent.action.APP_PERM_EDITOR").apply {
            setClassName("com.miui.securitycenter", "com.miui.permcenter.permissions.PermissionsEditorActivity")
            putExtra("extra_pkgname", context.packageName)
        }
        if (tryStart(context, editor)) return
        openAppDetails(context)
    }

    private fun openAppDetails(context: Context) {
        tryStart(
            context,
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
        )
    }

    private fun tryStart(context: Context, intent: Intent): Boolean {
        return try {
            if (context !is Activity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        } catch (e: Exception) {
            Log.d(TAG, "Settings screen unavailable: ${e.message}")
            false
        }
    }
}
