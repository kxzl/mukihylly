package dev.example.mukihylly

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    // One worker: photos are converted one at a time and must not block the UI thread.
    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.example.mukihylly/photo_encoder")
            .setMethodCallHandler { call, result ->
                if (call.method != "encodeWebp") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val png = call.argument<ByteArray>("png")
                val quality = call.argument<Int>("quality") ?: 80
                if (png == null) {
                    result.error("bad_args", "png missing", null)
                    return@setMethodCallHandler
                }
                val main = Handler(Looper.getMainLooper())
                worker.execute {
                    val out = try {
                        encodeWebp(png, quality)
                    } catch (e: Throwable) { // OutOfMemoryError included: the caller keeps the PNG
                        null
                    }
                    main.post { result.success(out) }
                }
            }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    companion object {
        /** Lossy WebP with alpha of a PNG, or null when it cannot be decoded or encoded. */
        fun encodeWebp(png: ByteArray, quality: Int): ByteArray? {
            val bitmap = BitmapFactory.decodeByteArray(png, 0, png.size) ?: return null
            try {
                val out = ByteArrayOutputStream()
                // API 30 has the explicit lossy format. Before, WEBP is lossy below quality 100.
                val format = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    Bitmap.CompressFormat.WEBP_LOSSY
                } else {
                    @Suppress("DEPRECATION")
                    Bitmap.CompressFormat.WEBP
                }
                if (!bitmap.compress(format, quality.coerceIn(1, 99), out)) return null
                return out.toByteArray()
            } finally {
                bitmap.recycle()
            }
        }
    }
}
