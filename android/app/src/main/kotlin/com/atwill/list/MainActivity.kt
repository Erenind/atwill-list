package com.atwill.list

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.InputStream
import java.io.OutputStream

class MainActivity : FlutterActivity() {
    private data class PendingExport(
        val bytes: ByteArray,
        val result: MethodChannel.Result,
    )

    private data class PendingImageImport(
        val maxCount: Int,
        val result: MethodChannel.Result,
    )

    private var pendingExport: PendingExport? = null
    private var pendingImageImport: PendingImageImport? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveCsv" -> saveCsv(call.argument("suggestedName"), call.argument("bytes"), result)
                "pickImages" -> pickImages(
                    call.argument<Number>("maxCount")?.toInt() ?: MAX_IMAGE_COUNT,
                    result,
                )
                else -> result.notImplemented()
            }
        }
    }

    private fun saveCsv(
        suggestedName: String?,
        bytes: ByteArray?,
        result: MethodChannel.Result,
    ) {
        if (pendingExport != null || pendingImageImport != null) {
            result.error("busy", "另一个导出操作正在进行", null)
            return
        }
        if (bytes == null) {
            result.error("invalid_arguments", "缺少 CSV 数据", null)
            return
        }

        pendingExport = PendingExport(bytes, result)
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "text/csv"
            putExtra(Intent.EXTRA_TITLE, suggestedName ?: "atwill-list.csv")
        }

        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, CREATE_CSV_REQUEST_CODE)
        } catch (error: Exception) {
            pendingExport = null
            result.error("unavailable", error.message, null)
        }
    }

    private fun pickImages(maxCount: Int, result: MethodChannel.Result) {
        if (pendingExport != null || pendingImageImport != null) {
            result.error("busy", "另一个文件操作正在进行", null)
            return
        }

        pendingImageImport = PendingImageImport(
            maxCount.coerceIn(1, MAX_IMAGE_COUNT),
            result,
        )
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf("image/jpeg", "image/png", "image/webp"),
            )
        }

        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, PICK_IMAGES_REQUEST_CODE)
        } catch (error: Exception) {
            pendingImageImport = null
            result.error("unavailable", error.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            CREATE_CSV_REQUEST_CODE -> handleSaveCsvResult(resultCode, data)
            PICK_IMAGES_REQUEST_CODE -> handlePickImagesResult(resultCode, data)
        }
    }

    private fun handleSaveCsvResult(resultCode: Int, data: Intent?) {
        val pending = pendingExport ?: return
        pendingExport = null
        if (resultCode != Activity.RESULT_OK) {
            pending.result.success(null)
            return
        }

        val uri = data?.data
        if (uri == null) {
            pending.result.error("missing_uri", "未选择保存位置", null)
            return
        }

        try {
            val output = contentResolver.openOutputStream(uri)
                ?: throw IllegalStateException("无法打开导出文件")
            output.use { stream ->
                stream.write(pending.bytes)
                stream.flush()
            }
            pending.result.success(displayName(uri))
        } catch (error: Exception) {
            pending.result.error("write_failed", error.message, null)
        }
    }

    private fun handlePickImagesResult(resultCode: Int, data: Intent?) {
        val pending = pendingImageImport ?: return
        pendingImageImport = null
        if (resultCode != Activity.RESULT_OK) {
            pending.result.success(null)
            return
        }

        val uris = mutableListOf<Uri>()
        val clipData = data?.clipData
        if (clipData != null) {
            for (index in 0 until clipData.itemCount) {
                clipData.getItemAt(index).uri?.let(uris::add)
            }
        } else {
            data?.data?.let(uris::add)
        }
        if (uris.isEmpty()) {
            pending.result.error("missing_uri", "未选择图片", null)
            return
        }

        val uniqueUris = uris.distinct()
        val selectedUris = uniqueUris.take(pending.maxCount)
        val notices = mutableListOf<String>()
        if (uniqueUris.size > pending.maxCount) {
            notices.add(
                "单次最多 $MAX_IMAGE_COUNT 张图片，已忽略多选的 ${uniqueUris.size - pending.maxCount} 张",
            )
        }

        val targetDirectory = File(cacheDir, "picked_images")
        if (targetDirectory.exists() && !targetDirectory.deleteRecursively()) {
            pending.result.error("cache_failed", "无法清理图片缓存", null)
            return
        }
        if (!targetDirectory.mkdirs() && !targetDirectory.isDirectory) {
            pending.result.error("cache_failed", "无法创建图片缓存", null)
            return
        }

        val paths = mutableListOf<String>()
        selectedUris.forEachIndexed { index, uri ->
            val name = displayName(uri, "image_$index.jpg")
            val safeName = name
                .substringAfterLast('/')
                .substringAfterLast('\\')
                .takeIf { it.isNotBlank() } ?: "image_$index.jpg"
            val outputFile = File(targetDirectory, "${index}_$safeName")

            try {
                val input = contentResolver.openInputStream(uri)
                    ?: throw IllegalStateException("无法打开图片")
                val withinLimit = input.use { source ->
                    outputFile.outputStream().use { target ->
                        copyWithLimit(source, target)
                    }
                }
                if (!withinLimit) {
                    outputFile.delete()
                    notices.add("$name 超过 10 MB，已忽略")
                    return@forEachIndexed
                }
                paths.add(outputFile.absolutePath)
            } catch (error: Exception) {
                outputFile.delete()
                notices.add("$name 无法读取，已忽略")
            }
        }

        pending.result.success(
            mapOf(
                "paths" to paths,
                "notices" to notices,
            ),
        )
    }

    private fun copyWithLimit(input: InputStream, output: OutputStream): Boolean {
        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
        var total = 0L
        while (true) {
            val count = input.read(buffer)
            if (count == -1) {
                return true
            }
            total += count
            if (total > MAX_IMAGE_BYTES) {
                return false
            }
            output.write(buffer, 0, count)
        }
    }

    private fun displayName(uri: Uri, fallback: String = "atwill-list.csv"): String {
        contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val column = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (column >= 0) {
                    cursor.getString(column)?.takeIf { it.isNotBlank() }?.let {
                        return it
                    }
                }
            }
        }
        return uri.lastPathSegment ?: fallback
    }

    companion object {
        private const val CHANNEL_NAME = "com.atwill.list/file_dialog"
        private const val CREATE_CSV_REQUEST_CODE = 4107
        private const val PICK_IMAGES_REQUEST_CODE = 4108
        private const val MAX_IMAGE_COUNT = 4
        private const val MAX_IMAGE_BYTES = 10L * 1024 * 1024
    }
}
