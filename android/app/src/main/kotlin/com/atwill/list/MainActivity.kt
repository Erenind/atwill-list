package com.atwill.list

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private data class PendingExport(
        val bytes: ByteArray,
        val result: MethodChannel.Result,
    )

    private var pendingExport: PendingExport? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveCsv" -> saveCsv(call.argument("suggestedName"), call.argument("bytes"), result)
                else -> result.notImplemented()
            }
        }
    }

    private fun saveCsv(
        suggestedName: String?,
        bytes: ByteArray?,
        result: MethodChannel.Result,
    ) {
        if (pendingExport != null) {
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

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != CREATE_CSV_REQUEST_CODE) {
            return
        }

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

    private fun displayName(uri: Uri): String {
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
        return uri.lastPathSegment ?: "atwill-list.csv"
    }

    companion object {
        private const val CHANNEL_NAME = "com.atwill.list/file_dialog"
        private const val CREATE_CSV_REQUEST_CODE = 4107
    }
}
