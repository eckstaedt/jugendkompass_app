package io.stephanus.jugendkompass

import android.app.WallpaperManager
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import com.ryanheise.audioservice.AudioServiceActivity

class MainActivity : AudioServiceActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Enable edge-to-edge for Android 15+ compatibility
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            WindowCompat.setDecorFitsSystemWindows(window, false)
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Push switch: the page where the user allows notifications again.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jugendkompass/phone_settings")
            .setMethodCallHandler { call, result ->
                if (call.method != "openNotifications") { result.notImplemented(); return@setMethodCallHandler }
                try {
                    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                    }
                    startActivity(intent)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("failed", e.message, null)
                }
            }
        // "Als Hintergrundbild": the rendered verse image (already in the phone's
        // format) goes straight on the lock or home screen, without a crop screen.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jugendkompass/wallpaper")
            .setMethodCallHandler { call, result ->
                if (call.method != "setWallpaper") { result.notImplemented(); return@setMethodCallHandler }
                val path = call.argument<String>("path")
                if (path == null) { result.error("no_path", "path missing", null); return@setMethodCallHandler }
                val lock = call.argument<String>("target") == "lock"
                thread {
                    try {
                        val wm = WallpaperManager.getInstance(applicationContext)
                        val bitmap = BitmapFactory.decodeFile(path)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            wm.setBitmap(bitmap, null, true,
                                if (lock) WallpaperManager.FLAG_LOCK else WallpaperManager.FLAG_SYSTEM)
                        } else {
                            wm.setBitmap(bitmap)
                        }
                        runOnUiThread { result.success("set") }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("failed", e.message, null) }
                    }
                }
            }
    }
}
