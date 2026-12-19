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
import java.util.concurrent.RejectedExecutionException

class MainActivity : FlutterActivity() {
    // One worker: photos are converted one at a time and must not block the UI thread.
    private val worker = Executors.newSingleThreadExecutor()
    // The backup folder copy has its own worker: a slow cloud folder must not hold up photo conversion.
    private val folderWorker = Executors.newSingleThreadExecutor()
    private val folderCopy = FolderCopy(this, folderWorker)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FolderCopy.CHANNEL)
            .setMethodCallHandler(folderCopy::handle)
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
                try {
                    worker.execute {
                        val out = try {
                            encodeWebp(png, quality)
                        } catch (e: Throwable) { // OutOfMemoryError included: the caller keeps the PNG
                            null
                        }
                        main.post { result.success(out) }
                    }
                } catch (e: RejectedExecutionException) {
                    // The activity is being destroyed: the caller keeps the PNG.
                    result.success(null)
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        if (!folderCopy.onActivityResult(requestCode, resultCode, data)) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        folderWorker.shutdown()
        super.onDestroy()
    }

    companion object {
        /** The most input bytes and the most pixels on a side that are decoded. App photos are 512 px; a
         * photo from an imported backup can be any size, and a huge one must not exhaust the heap. */
        const val MAX_INPUT_BYTES = 20 * 1024 * 1024
        const val MAX_SIDE = 4096

        /**
         * Lossy WebP with alpha of a PNG, or null when it cannot be decoded or encoded, or is above the
         * limits (the caller keeps the PNG).
         */
        fun encodeWebp(png: ByteArray, quality: Int): ByteArray? {
            if (png.size > MAX_INPUT_BYTES) return null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(png, 0, png.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
            if (bounds.outWidth > MAX_SIDE || bounds.outHeight > MAX_SIDE) return null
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
