package com.hamadacapoo.buildapp

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "buildapp/native"
    private var pendingPickResult: MethodChannel.Result? = null
    private val pickZipRequest = 4321

    // المحرك بيفضل شغال حتى لو الشاشة اتقفلت، عشان المتابعة تستمر.
    override fun provideFlutterEngine(context: android.content.Context): FlutterEngine {
        val cache = io.flutter.embedding.engine.FlutterEngineCache.getInstance()
        return cache.get("main") ?: FlutterEngine(context.applicationContext).also { cache.put("main", it) }
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    private fun askBattery() {
        val power = getSystemService(android.os.PowerManager::class.java)
        if (power.isIgnoringBatteryOptimizations(packageName)) return
        startActivity(
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                .setData(Uri.parse("package:$packageName")))
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 77) askBattery()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "canInstall" -> result.success(canInstall())
                        "openInstallSettings" -> {
                            openInstallSettings()
                            result.success(true)
                        }
                        "installApk" -> {
                            val path = call.argument<String>("path")
                            if (path == null) {
                                result.success("مسار الملف مش موجود.")
                            } else {
                                result.success(installApk(path))
                            }
                        }
                        "saveToDownloads" -> {
                            val path = call.argument<String>("path")
                            val name = call.argument<String>("name") ?: "app.apk"
                            if (path == null) {
                                result.success("")
                            } else {
                                result.success(saveToDownloads(path, name))
                            }
                        }
                        "shareFile" -> {
                            val path = call.argument<String>("path")
                            val name = call.argument<String>("name") ?: "app.apk"
                            if (path != null) shareFile(path, name)
                            result.success(true)
                        }
                        "startWatch" -> {
                            val title = call.argument<String>("title") ?: "Build App"
                            val body = call.argument<String>("body") ?: ""
                            BuildWatchService.start(this, title, body)
                            result.success(true)
                        }
                        "updateWatch" -> {
                            val title = call.argument<String>("title") ?: "Build App"
                            val body = call.argument<String>("body") ?: ""
                            BuildWatchService.update(this, title, body)
                            result.success(true)
                        }
                        "stopWatch" -> {
                            BuildWatchService.stop(this)
                            result.success(true)
                        }
                        "prepareBackground" -> {
                            if (Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission("android.permission.POST_NOTIFICATIONS") != 0) {
                                requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 77)
                            } else {
                                askBattery()
                            }
                            result.success(true)
                        }
                        "alert" -> {
                            BuildWatchService.alert(
                                this,
                                call.argument<String>("title") ?: "Build App",
                                call.argument<String>("body") ?: "")
                            result.success(true)
                        }
                        "pickZip" -> {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(
                                    Intent.EXTRA_MIME_TYPES,
                                    arrayOf(
                                        "application/zip",
                                        "application/x-zip-compressed",
                                        "application/octet-stream"
                                    )
                                )
                            }
                            pendingPickResult = result
                            startActivityForResult(intent, pickZipRequest)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("native_error", e.message, null)
                }
            }
    }

    private fun canInstall(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return packageManager.canRequestPackageInstalls()
    }

    private fun openInstallSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
            .setData(Uri.parse("package:$packageName"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    private fun installApk(path: String): String {
        val file = File(path)
        if (!file.exists()) return "ملف التطبيق مش موجود."
        if (!canInstall()) return "لازم تسمح للتطبيق إنه يثبّت تطبيقات من الإعدادات."
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            startActivity(intent)
            "بنجهّز التثبيت، وافق على شاشة التثبيت."
        } catch (e: ActivityNotFoundException) {
            "مفيش مثبّت تطبيقات متاح على الجهاز."
        }
    }

    private fun saveToDownloads(path: String, name: String): String {
        val source = File(path)
        if (!source.exists()) return ""
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, name)
                    put(MediaStore.Downloads.MIME_TYPE, "application/vnd.android.package-archive")
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val resolver = contentResolver
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: return ""
                resolver.openOutputStream(uri)?.use { out ->
                    source.inputStream().use { input -> input.copyTo(out) }
                }
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                "التنزيلات/$name"
            } else {
                @Suppress("DEPRECATION")
                val dir = Environment.getExternalStoragePublicDirectory(
                    Environment.DIRECTORY_DOWNLOADS
                )
                if (!dir.exists()) dir.mkdirs()
                val target = File(dir, name)
                source.copyTo(target, overwrite = true)
                target.absolutePath
            }
        } catch (e: Exception) {
            ""
        }
    }

    private fun shareFile(path: String, name: String) {
        val file = File(path)
        if (!file.exists()) return
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_SEND)
            .setType("application/vnd.android.package-archive")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(Intent.createChooser(intent, name))
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != pickZipRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val pending = pendingPickResult
        pendingPickResult = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            pending?.success(null)
            return
        }
        try {
            val out = File(cacheDir, "upload_" + System.currentTimeMillis() + ".zip")
            contentResolver.openInputStream(uri)?.use { input ->
                out.outputStream().use { output -> input.copyTo(output) }
            }
            pending?.success(out.absolutePath)
        } catch (e: Exception) {
            pending?.success(null)
        }
    }
}
