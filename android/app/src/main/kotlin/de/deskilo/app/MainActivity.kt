package de.deskilo.app

import android.content.ContentValues
import android.content.Intent
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    // #2559 C1 — the app-switcher privacy cover (SwitcherCover.kt). It sees
    // the pause before Flutter does, so the cover is in the last frame.
    private val switcherCover = SwitcherCover(this)

    // #4906 — a board on this device's USB port, relayed to the business.
    private val usbSerial = UsbSerialHost(this)

    override fun onPause() {
        switcherCover.onPause()
        super.onPause()
    }

    override fun onResume() {
        switcherCover.onResume()
        super.onResume()
    }

    // A board plugged in opens the app (device_filter.xml): the port list is sent again.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == UsbManager.ACTION_USB_DEVICE_ATTACHED) usbSerial.refresh()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        usbSerial.detach()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        switcherCover.attach(flutterEngine.dartExecutor.binaryMessenger)
        usbSerial.attach(flutterEngine.dartExecutor.binaryMessenger)
        // Kiosk pinning: while kiosk mode is confirmed the app pins
        // itself (screen pinning / lock task) so the pad cannot leave
        // it — home, recents and notifications are blocked by the
        // system. Best-effort: without device-owner provisioning Android
        // shows its one-time pinning confirmation.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "deskilo/kiosk",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "lock" -> result.success(
                    runCatching { startLockTask() }.isSuccess,
                )
                "unlock" -> result.success(
                    runCatching { stopLockTask() }.isSuccess,
                )
                else -> result.notImplemented()
            }
        }
        // #1824 — screen-capture protection for the messenger. While a
        // conversation is on screen the window is FLAG_SECURE: screenshots
        // and recordings come out black and the recents preview is
        // hidden. `enable` answers whether the screen is being captured
        // right now; Android blocks rather than detects, so: never.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "deskilo/capture",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "enable" -> {
                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(false)
                }
                "disable" -> {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // Local-save channel: exports (bill/badge/config PDFs, XML) land
        // in the USER-VISIBLE Downloads collection via MediaStore — no
        // runtime permission needed on API 29+. Pre-29 falls back to the
        // public Downloads directory (legacy external storage).
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "deskilo/downloads",
        ).setMethodCallHandler { call, result ->
            if (call.method != "save") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val fileName = call.argument<String>("fileName")
            val bytes = call.argument<ByteArray>("bytes")
            val mimeType = call.argument<String>("mimeType")
                ?: "application/octet-stream"
            if (fileName == null || bytes == null) {
                result.error("bad_args", "fileName and bytes required", null)
                return@setMethodCallHandler
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val values = ContentValues().apply {
                        put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                        put(MediaStore.Downloads.MIME_TYPE, mimeType)
                        put(MediaStore.Downloads.IS_PENDING, 1)
                    }
                    val resolver = contentResolver
                    val uri = resolver.insert(
                        MediaStore.Downloads.EXTERNAL_CONTENT_URI, values,
                    ) ?: throw IllegalStateException("MediaStore insert failed")
                    resolver.openOutputStream(uri)?.use { it.write(bytes) }
                        ?: throw IllegalStateException("openOutputStream failed")
                    values.clear()
                    values.put(MediaStore.Downloads.IS_PENDING, 0)
                    resolver.update(uri, values, null, null)
                    // MediaStore keeps a name of its own when the requested
                    // one is taken ("x (1).pdf"): the app reports the entry
                    // it wrote, never the name it asked for.
                    val savedName = resolver.query(
                        uri, arrayOf(MediaStore.Downloads.DISPLAY_NAME),
                        null, null, null,
                    )?.use { if (it.moveToFirst()) it.getString(0) else null }
                        ?: fileName
                    result.success(
                        "${Environment.DIRECTORY_DOWNLOADS}/$savedName",
                    )
                } else {
                    @Suppress("DEPRECATION")
                    val dir = Environment.getExternalStoragePublicDirectory(
                        Environment.DIRECTORY_DOWNLOADS,
                    )
                    dir.mkdirs()
                    val file = File(dir, fileName)
                    file.writeBytes(bytes)
                    result.success(file.absolutePath)
                }
            } catch (e: Exception) {
                result.error("save_failed", e.message, null)
            }
        }
    }
}
