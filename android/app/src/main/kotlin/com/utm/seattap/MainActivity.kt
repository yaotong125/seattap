package com.utm.seattap

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.utm.seattap/external_launcher"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openUrl" -> {
                    val rawUrl = call.argument<String>("url")
                    if (rawUrl.isNullOrBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(rawUrl)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: ActivityNotFoundException) {
                        result.success(false)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.utm.seattap/media_downloader"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveMedia" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val fileName = call.argument<String>("fileName") ?: "seattap_attachment"
                    val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                    val isImage = call.argument<Boolean>("isImage") ?: false
                    if (bytes == null || bytes.isEmpty()) {
                        result.success(mapOf("saved" to false, "error" to "Empty file data"))
                        return@setMethodCallHandler
                    }
                    try {
                        val savedMap = saveToDeviceStorage(bytes, fileName, mimeType, isImage)
                        result.success(savedMap)
                    } catch (e: Exception) {
                        result.success(mapOf("saved" to false, "error" to (e.message ?: "Save failed")))
                    }
                }
                "openContentUri" -> {
                    val rawUri = call.argument<String>("uri")
                    val mimeType = call.argument<String>("mimeType") ?: "*/*"
                    if (rawUri.isNullOrBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val uri = Uri.parse(rawUri)
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, mimeType)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun saveToDeviceStorage(
        bytes: ByteArray,
        fileName: String,
        mimeType: String,
        isImage: Boolean
    ): Map<String, Any?> {
        val safeName = fileName.replace(Regex("[^A-Za-z0-9._-]"), "_").ifBlank { "seattap_file" }
        val relativeDir = if (isImage) {
            "${Environment.DIRECTORY_PICTURES}/SeatTap"
        } else {
            "${Environment.DIRECTORY_DOWNLOADS}/SeatTap"
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val collection = if (isImage) {
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            } else {
                MediaStore.Downloads.EXTERNAL_CONTENT_URI
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, safeName)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, relativeDir)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val resolver = applicationContext.contentResolver
            val uri = resolver.insert(collection, values)
                ?: return mapOf("saved" to false, "error" to "MediaStore insert failed")

            try {
                resolver.openOutputStream(uri)?.use { out ->
                    out.write(bytes)
                    out.flush()
                } ?: return mapOf("saved" to false, "error" to "Unable to open output stream")

                val publishValues = ContentValues().apply {
                    put(MediaStore.MediaColumns.IS_PENDING, 0)
                }
                resolver.update(uri, publishValues, null, null)
                return mapOf(
                    "saved" to true,
                    "fileName" to safeName,
                    "uri" to uri.toString(),
                    "displayLocation" to relativeDir
                )
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
        }

        val baseDir = applicationContext.getExternalFilesDir(
            if (isImage) Environment.DIRECTORY_PICTURES else Environment.DIRECTORY_DOWNLOADS
        ) ?: applicationContext.filesDir
        val targetDir = File(baseDir, "SeatTap").apply { mkdirs() }
        val outFile = File(targetDir, safeName)
        FileOutputStream(outFile).use { it.write(bytes) }
        MediaScannerConnection.scanFile(
            applicationContext,
            arrayOf(outFile.absolutePath),
            arrayOf(mimeType),
            null
        )
        return mapOf(
            "saved" to true,
            "fileName" to safeName,
            "uri" to Uri.fromFile(outFile).toString(),
            "displayLocation" to relativeDir
        )
    }
}
