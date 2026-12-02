package com.example.assist_interiors_dashboard

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val PDF_CHANNEL = "assist_interiors/pdf_actions"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PDF_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToDownloads" -> {
                        val rawName = call.argument<String>("fileName") ?: "Document.pdf"
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("INVALID_BYTES", "PDF byte data is empty.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val savedInfo = savePdfToDownloads(rawName, bytes)
                            result.success(savedInfo)
                        } catch (e: Exception) {
                            result.error("SAVE_FAILED", e.message, null)
                        }
                    }

                    "openPdfViewer" -> {
                        val rawName = call.argument<String>("fileName") ?: "Document.pdf"
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null || bytes.isEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            val opened = openPdfInSystemViewer(rawName, bytes)
                            result.success(opened)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun sanitizePdfFileName(rawName: String): String {
        val cleaned = rawName
            .replace(Regex("[^a-zA-Z0-9._-]"), "_")
            .replace(Regex("_+"), "_")
            .trim('_')
        val base = if (cleaned.isEmpty()) "Document" else cleaned
        return if (base.lowercase().endsWith(".pdf")) base else "$base.pdf"
    }

    private fun savePdfToDownloads(rawName: String, bytes: ByteArray): Map<String, String> {
        val safeName = sanitizePdfFileName(rawName)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = applicationContext.contentResolver
            val contentValues = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, safeName)
                put(MediaStore.MediaColumns.MIME_TYPE, "application/pdf")
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, contentValues)
                ?: throw IllegalStateException("Unable to create entry in MediaStore Downloads.")

            resolver.openOutputStream(uri)?.use { out ->
                out.write(bytes)
                out.flush()
            } ?: throw IllegalStateException("Unable to open Downloads output stream.")

            val finalizeValues = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
            }
            resolver.update(uri, finalizeValues, null, null)

            return mapOf(
                "uri" to uri.toString(),
                "displayPath" to "Downloads/$safeName"
            )
        }

        @Suppress("DEPRECATION")
        val downloadsDir = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_DOWNLOADS
        )?.takeIf { it.exists() || it.mkdirs() }
            ?: getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
            ?: cacheDir

        val outFile = File(downloadsDir, safeName)
        FileOutputStream(outFile).use { out ->
            out.write(bytes)
            out.flush()
        }
        return mapOf(
            "path" to outFile.absolutePath,
            "displayPath" to "Downloads/${outFile.name}"
        )
    }

    private fun openPdfInSystemViewer(rawName: String, bytes: ByteArray): Boolean {
        val safeName = sanitizePdfFileName(rawName)
        val shareDir = File(cacheDir, "share")
        if (!shareDir.exists() && !shareDir.mkdirs()) {
            return false
        }
        val shareFile = File(shareDir, safeName)
        FileOutputStream(shareFile).use { out ->
            out.write(bytes)
            out.flush()
        }

        val authority = "${applicationContext.packageName}.flutter.printing"
        val contentUri = FileProvider.getUriForFile(this, authority, shareFile)

        val viewIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(contentUri, "application/pdf")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }

        val resolved = packageManager.queryIntentActivities(
            viewIntent,
            PackageManager.MATCH_DEFAULT_ONLY
        )
        for (info in resolved) {
            grantUriPermission(
                info.activityInfo.packageName,
                contentUri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        }

        return try {
            startActivity(viewIntent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
