package com.zrayjay.bookkeeping

import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val pendingSharedImages = mutableListOf<String>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        collectSharedImages(intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bookkeeping/image")
            .setMethodCallHandler { call, result ->
                if (call.method == "isCameraAvailable") {
                    val cameraAvailable =
                        packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY) ||
                            packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA)
                    result.success(cameraAvailable)
                    return@setMethodCallHandler
                }
                if (call.method != "convertToJpeg") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                val target = call.argument<String>("target")
                val quality = call.argument<Int>("quality") ?: 92
                if (path.isNullOrBlank() || target.isNullOrBlank()) {
                    result.error("bad_args", "缺少图片路径", null)
                    return@setMethodCallHandler
                }
                Thread {
                    try {
                        convertToJpeg(path, target, quality)
                        runOnUiThread { result.success(target) }
                    } catch (error: Exception) {
                        runOnUiThread { result.error("convert_failed", error.message, null) }
                    }
                }.start()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bookkeeping/update")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("bad_args", "缺少安装包路径", null)
                            return@setMethodCallHandler
                        }
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                        Uri.parse("package:$packageName"),
                                    ),
                                )
                                result.error("need_permission", "请允许安装未知应用后再试", null)
                                return@setMethodCallHandler
                            }
                            installApk(path)
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("install_failed", error.message, null)
                        }
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.error("bad_args", "缺少链接", null)
                            return@setMethodCallHandler
                        }
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("open_failed", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bookkeeping/share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeSharedImages" -> {
                        val items = pendingSharedImages.toList()
                        pendingSharedImages.clear()
                        result.success(items)
                    }
                    "takePasteboardImage" -> result.success(null)
                    "latestRecentImage" -> {
                        val maxAgeMs = (call.argument<Number>("maxAgeMs") ?: 15 * 60 * 1000).toLong()
                        Thread {
                            try {
                                val path = latestRecentImage(maxAgeMs)
                                runOnUiThread { result.success(path) }
                            } catch (error: Exception) {
                                runOnUiThread { result.success(null) }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        collectSharedImages(intent)
    }

    private fun collectSharedImages(intent: Intent?) {
        if (intent == null) return
        val action = intent.action ?: return
        val uris = mutableListOf<Uri>()
        if (action == Intent.ACTION_SEND) {
            val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            if (uri != null) uris.add(uri)
        } else if (action == Intent.ACTION_SEND_MULTIPLE) {
            val extras = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
            if (extras != null) uris.addAll(extras)
        }
        for (uri in uris) {
            val path = copyUriToCache(uri) ?: continue
            pendingSharedImages.add(path)
        }
        if (uris.isNotEmpty()) {
            intent.action = Intent.ACTION_MAIN
        }
    }

    private fun copyUriToCache(uri: Uri): String? {
        return try {
            val folder = File(cacheDir, "shared-captures")
            if (!folder.exists()) folder.mkdirs()
            val target = File(folder, "share-${System.currentTimeMillis()}-${pendingSharedImages.size}.jpg")
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(target).use { output -> input.copyTo(output) }
            } ?: return null
            target.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun latestRecentImage(maxAgeMs: Long): String? {
        val projection = arrayOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.DATE_ADDED,
        )
        val sort = "${MediaStore.Images.Media.DATE_ADDED} DESC"
        contentResolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            projection,
            null,
            null,
            sort,
        )?.use { cursor ->
            if (!cursor.moveToFirst()) return null
            val id = cursor.getLong(0)
            val addedSec = cursor.getLong(1)
            val ageMs = System.currentTimeMillis() - addedSec * 1000
            if (ageMs > maxAgeMs) return null
            val uri = Uri.withAppendedPath(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id.toString())
            return copyUriToCache(uri)
        }
        return null
    }

    private fun convertToJpeg(path: String, target: String, quality: Int) {
        val bitmap = BitmapFactory.decodeFile(path)
            ?: throw IllegalStateException("无法读取图片")
        FileOutputStream(target).use { output ->
            if (!bitmap.compress(Bitmap.CompressFormat.JPEG, quality.coerceIn(1, 100), output)) {
                throw IllegalStateException("无法把图片转成 JPEG")
            }
        }
        bitmap.recycle()
    }

    private fun installApk(path: String) {
        val file = File(path)
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }
}
