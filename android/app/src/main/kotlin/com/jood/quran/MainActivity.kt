package com.jood.quran

import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val UPDATE_CHANNEL = "com.jood.quran/update"
        private const val IMAGE_CHANNEL = "com.jood.quran/image_actions"
        private const val OVERLAY_CHANNEL = "com.jood.quran/jannah_overlay"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "openInstaller") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val file = File(requireNotNull(call.argument<String>("path"))).canonicalFile
                    require(file.parentFile == File(cacheDir, "updates").canonicalFile ||
                        file.parentFile == File(filesDir, "updates").canonicalFile)
                    require(file.isFile && file.extension.equals("apk", ignoreCase = true))
                    val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
                    val installer = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, "application/vnd.android.package-archive")
                        clipData = ClipData.newRawUri("Update", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(installer)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("INSTALLER_UNAVAILABLE", e.javaClass.simpleName, null)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, IMAGE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "copyImageToClipboard" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "jood_ayah.png"
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("INVALID_ARGS", "Empty image bytes", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val uri = saveToCacheAndGetUri(bytes, fileName)
                            val clipboard =
                                getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                            val clip = ClipData.newUri(contentResolver, "آية قرآنية", uri)
                            clipboard.setPrimaryClip(clip)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("CLIPBOARD_ERROR", e.message ?: "Failed to copy image", null)
                        }
                    }

                    "shareImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "jood_ayah.png"
                        val text = call.argument<String>("text")
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("INVALID_ARGS", "Empty image bytes", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val uri = saveToCacheAndGetUri(bytes, fileName)
                            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "image/png"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                if (!text.isNullOrBlank()) {
                                    putExtra(Intent.EXTRA_TEXT, text)
                                }
                                clipData = ClipData.newRawUri("آية قرآنية", uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            val chooser = Intent.createChooser(sendIntent, "مشاركة الآية كصورة")
                            val targets = packageManager.queryIntentActivities(
                                chooser,
                                PackageManager.MATCH_DEFAULT_ONLY
                            )
                            for (resolveInfo in targets) {
                                grantUriPermission(
                                    resolveInfo.activityInfo.packageName,
                                    uri,
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                                )
                            }
                            startActivity(chooser)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SHARE_ERROR", e.message ?: "Failed to share image", null)
                        }
                    }

                    "saveImageToGallery" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "jood_ayah.png"
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("INVALID_ARGS", "Empty image bytes", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val savedLocation = saveToPictures(bytes, fileName)
                            result.success(savedLocation)
                        } catch (e: Exception) {
                            result.error("SAVE_ERROR", e.message ?: "Failed to save image", null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        val overlayChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, OVERLAY_CHANNEL)
        JannahOverlayService.onCountUpdatedListener = {
            try {
                overlayChannel.invokeMethod("onOverlayCountChanged", null)
            } catch (_: Exception) {}
        }
        JannahOverlayService.onSizeUpdatedListener = { sizeDp ->
            try {
                overlayChannel.invokeMethod("onOverlaySizeChanged", sizeDp)
            } catch (_: Exception) {}
        }
        overlayChannel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> result.success(Settings.canDrawOverlays(this))
                    "openPermissionSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) { result.error("SETTINGS_ERROR", e.message, null) }
                    }
                    "startOverlay" -> {
                        if (!Settings.canDrawOverlays(this)) { result.success(false); return@setMethodCallHandler }
                        try {
                            val svcIntent = Intent(this, JannahOverlayService::class.java).apply { action = JannahOverlayService.ACTION_START }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(svcIntent) else startService(svcIntent)
                            result.success(true)
                        } catch (e: Exception) { result.error("START_OVERLAY_ERROR", e.message, null) }
                    }
                    "stopOverlay" -> {
                        try {
                            stopService(Intent(this, JannahOverlayService::class.java))
                            result.success(true)
                        } catch (e: Exception) { result.error("STOP_OVERLAY_ERROR", e.message, null) }
                    }
                    "isOverlayRunning" -> result.success(JannahOverlayService.isRunning)
                    "refreshOverlay" -> {
                        if (JannahOverlayService.isRunning) {
                            try { startService(Intent(this, JannahOverlayService::class.java).apply { action = JannahOverlayService.ACTION_REFRESH }) } catch (_: Exception) {}
                        }
                        result.success(true)
                    }
                    "resizeOverlay" -> {
                        val sizeDp = call.argument<Int>("sizeDp") ?: JannahOverlayService.DEFAULT_CIRCLE_SIZE_DP
                        if (JannahOverlayService.isRunning) {
                            try {
                                startService(
                                    Intent(this, JannahOverlayService::class.java).apply {
                                        action = JannahOverlayService.ACTION_RESIZE
                                        putExtra(JannahOverlayService.EXTRA_CIRCLE_SIZE_DP, sizeDp)
                                    }
                                )
                            } catch (_: Exception) {}
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        JannahOverlayService.onCountUpdatedListener = null
        JannahOverlayService.onSizeUpdatedListener = null
        super.onDestroy()
    }

    private fun saveToCacheAndGetUri(bytes: ByteArray, fileName: String): Uri {
        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val dir = File(cacheDir, "ayah_cards")
        if (!dir.exists()) {
            dir.mkdirs()
        }
        val outFile = File(dir, safeName)
        FileOutputStream(outFile).use { stream ->
            stream.write(bytes)
            stream.flush()
        }
        return FileProvider.getUriForFile(
            this,
            "$packageName.fileprovider",
            outFile
        )
    }

    private fun saveToPictures(bytes: ByteArray, fileName: String): String {
        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, safeName)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Jood")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                values
            ) ?: throw IllegalStateException("Could not create MediaStore record")
            contentResolver.openOutputStream(uri)?.use { stream ->
                stream.write(bytes)
                stream.flush()
            } ?: throw IllegalStateException("Could not open MediaStore stream")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return "${Environment.DIRECTORY_PICTURES}/Jood/$safeName"
        }

        @Suppress("DEPRECATION")
        val picturesDir = File(
            getExternalFilesDir(Environment.DIRECTORY_PICTURES) ?: filesDir,
            "Jood"
        )
        if (!picturesDir.exists()) {
            picturesDir.mkdirs()
        }
        val outFile = File(picturesDir, safeName)
        FileOutputStream(outFile).use { stream ->
            stream.write(bytes)
            stream.flush()
        }
        MediaScannerConnection.scanFile(
            this,
            arrayOf(outFile.absolutePath),
            arrayOf("image/png"),
            null
        )
        return outFile.absolutePath
    }
}
