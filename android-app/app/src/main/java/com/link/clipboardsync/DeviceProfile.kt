package com.link.clipboardsync

import android.app.WallpaperColors
import android.app.WallpaperManager
import android.content.Context
import android.graphics.Point
import android.hardware.display.DisplayManager
import android.os.Build
import android.util.Log
import android.view.Display
import android.view.RoundedCorner
import org.json.JSONArray
import org.json.JSONObject

/**
 * Describes what this phone looks like so the Mac can draw a matching thumbnail:
 * model name, real screen proportions, screen corner radius, camera cutout and the
 * wallpaper's colors. No permission is needed for any of it, and no image leaves the phone.
 */
object DeviceProfile {
    private const val TAG = "DeviceProfile"

    fun buildJson(context: Context): String {
        val json = JSONObject()
        json.put("type", "device_profile")
        json.put("manufacturer", Build.MANUFACTURER ?: "")
        json.put("model", Build.MODEL ?: "")
        try {
            addDisplayShape(context.applicationContext, json)
        } catch (e: Exception) {
            Log.w(TAG, "Display shape unavailable: ${e.message}")
        }
        try {
            wallpaperColorsHex(context.applicationContext)?.let { json.put("wallpaperColors", JSONArray(it)) }
        } catch (e: Exception) {
            Log.w(TAG, "Wallpaper colors unavailable: ${e.message}")
        }
        return json.toString()
    }

    @Suppress("DEPRECATION")
    private fun addDisplayShape(context: Context, json: JSONObject) {
        val dm = context.getSystemService(DisplayManager::class.java) ?: return
        val display = dm.getDisplay(Display.DEFAULT_DISPLAY) ?: return
        val size = Point()
        display.getRealSize(size)
        // Always describe the phone upright (portrait).
        val rotated = size.x > size.y
        val width = minOf(size.x, size.y)
        val height = maxOf(size.x, size.y)
        if (width <= 0 || height <= 0) return
        json.put("screenWidth", width)
        json.put("screenHeight", height)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val corner = display.getRoundedCorner(RoundedCorner.POSITION_TOP_LEFT)
            if (corner != null && corner.radius > 0) json.put("cornerRadius", corner.radius)
        }

        if (!rotated && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val rect = display.cutout?.boundingRects?.firstOrNull { it.top < height / 4 }
            if (rect != null && rect.width() > 0 && rect.height() > 0) {
                json.put("cutout", JSONObject().apply {
                    put("x", rect.left); put("y", rect.top)
                    put("width", rect.width()); put("height", rect.height())
                })
            }
        }
    }

    private fun wallpaperColorsHex(context: Context): List<String>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O_MR1) return null
        val colors: WallpaperColors = WallpaperManager.getInstance(context)
            .getWallpaperColors(WallpaperManager.FLAG_SYSTEM) ?: return null
        return listOfNotNull(colors.primaryColor, colors.secondaryColor, colors.tertiaryColor)
            .map { String.format("#%06X", 0xFFFFFF and it.toArgb()) }
            .takeIf { it.isNotEmpty() }
    }
}
