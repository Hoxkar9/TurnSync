package app.turnsync.mobile

import android.content.Intent
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var privatePdf = false
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "turnsync/documents")
            .setMethodCallHandler { call, result ->
                if (call.method !in listOf("pick","monthly")) result.notImplemented()
                else if (pending != null) result.error("busy", null, null)
                else {
                    privatePdf = call.method == "monthly"
                    pending = result
                    startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        type = if (privatePdf) "application/pdf" else "*/*"
                        addCategory(Intent.CATEGORY_OPENABLE)
                    }, 702)
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 702) return
        val reply = pending ?: return
        pending = null
        val uri = data?.data
        if (uri == null || resultCode != RESULT_OK) return reply.success(null)
        val strict = privatePdf
        Thread {
            try {
                val ext = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME),
                    null, null, null)?.use { c -> c.moveToFirst(); c.getString(0).substringAfterLast('.') }
                val memory = java.io.ByteArrayOutputStream()
                if (strict || ext.equals("pdf", true)) {
                    contentResolver.openInputStream(uri)!!.use { input ->
                        val buffer = ByteArray(8192)
                        while (true) {
                            val n = input.read(buffer)
                            if (n < 0) break
                            require(memory.size()+n <= 12000000)
                            memory.write(buffer,0,n)
                        }
                    }
                    val meta = mutableListOf<Map<String,Any>>()
                    val monthly = Monthly.read(applicationContext, memory.toByteArray(), strict, meta)
                    if (monthly != null) {
                        runOnUiThread { reply.success(mapOf("monthly" to monthly, "meta" to meta)) }
                        return@Thread
                    }
                }
                val file = File.createTempFile("roster", ".tmp", cacheDir)
                try {
                    contentResolver.openInputStream(uri)!!.use { input ->
                        file.outputStream().use { out ->
                            val buf = ByteArray(8192)
                            var total = 0
                            while (true) {
                                val n = input.read(buf)
                                if (n < 0) break
                                total += n
                                require(total <= 12000000)
                                out.write(buf, 0, n)
                            }
                        }
                    }
                    val rows = Documents.read(file, requireNotNull(ext))
                    runOnUiThread { reply.success(rows) }
                } finally { file.delete() }
            } catch (e: Exception) {
                runOnUiThread { reply.error("document", null, null) }
            }
        }.start()
    }
}
