package no.slob.mukihylly

import android.graphics.Bitmap
import android.content.Intent
import android.net.ConnectivityManager
import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.Surface
import android.view.accessibility.AccessibilityManager
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenter
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

class MainActivity : FlutterActivity() {
    // One worker: photos are converted one at a time and must not block the UI thread.
    private val worker = Executors.newSingleThreadExecutor()
    // The backup folder copy has its own worker: a slow cloud folder must not hold up photo conversion.
    private val folderWorker = Executors.newSingleThreadExecutor()
    private val folderCopy = FolderCopy(this, folderWorker)

    // Its own worker too: a picture that never decodes must not hold up the saving of photos.
    private val pictureWorker = Executors.newSingleThreadExecutor()
    private val pictureDecoder = PictureDecoder(pictureWorker)
    // On the same worker: two large pictures are never in memory at once.
    private val cleanPhoto = CleanPhoto(pictureDecoder, pictureWorker)

    // The live scan's cutouts, one at a time, off the UI thread, apart from the photo encoder.
    private val segWorker = Executors.newSingleThreadExecutor()
    private var segmenter: SubjectSegmenter? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        folderCopy.sweepSpares()
        folderCopy.restoreState(savedInstanceState)
        super.onCreate(savedInstanceState)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        folderCopy.saveState(outState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FolderCopy.CHANNEL)
            .setMethodCallHandler(folderCopy::handle)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PictureDecoder.CHANNEL)
            .setMethodCallHandler(pictureDecoder::handle)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CleanPhoto.CHANNEL)
            .setMethodCallHandler(cleanPhoto::handle)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "no.slob.mukihylly/phone_settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openAppSettings" -> result.success(openAppSettings())
                    "highContrastText" -> result.success(highContrastText())
                    "displayRotation" -> result.success(displayRotation())
                    "isActiveNetworkMetered" -> result.success(isActiveNetworkMetered())
                    // Only for the feedback the user reads and sends themselves.
                    "phoneModel" -> result.success(
                        mapOf("android" to Build.VERSION.RELEASE, "maker" to Build.MANUFACTURER, "model" to Build.MODEL),
                    )
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "no.slob.mukihylly/segmenter")
            .setMethodCallHandler { call, result -> segment(call, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "no.slob.mukihylly/photo_encoder")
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

    /** This app's page in the phone's settings. False when the phone has none. */
    private fun openAppSettings(): Boolean = try {
        startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)),
        )
        true
    } catch (e: Exception) {
        false
    }

    /**
     * True when the connection in use may cost money, null when the phone cannot say. With no
     * connection at all Android answers "metered", so that case is null: there is nothing to ask.
     */
    private fun isActiveNetworkMetered(): Boolean? = try {
        val connectivity = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        if (connectivity.activeNetwork == null) null else connectivity.isActiveNetworkMetered
    } catch (e: Exception) {
        null
    }

    /** How far the screen is turned from the device's natural way, in degrees, for the camera. */
    private fun displayRotation(): Int {
        val screen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay
        }
        return (screen?.rotation ?: Surface.ROTATION_0) * 90
    }

    /**
     * The live scan's cutout: RGBA pixels in, ML Kit's foreground confidence mask out as one byte a
     * pixel (0 to 255), the size of the input. No file and no PNG either way (the plugin writes a PNG
     * at quality 100 of the foreground bitmap). "release" frees the segmenter.
     */
    private fun segment(call: MethodCall, result: MethodChannel.Result) {
        val main = Handler(Looper.getMainLooper())
        // ML Kit words "still downloading" and "no Google Play" alike. False only when this phone has no
        // working Google Play services: one that is updating or too old passes with time.
        if (call.method == "playServices") {
            val status = GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(this)
            result.success(
                status != ConnectionResult.SERVICE_MISSING &&
                    status != ConnectionResult.SERVICE_INVALID &&
                    status != ConnectionResult.SERVICE_DISABLED,
            )
            return
        }
        if (call.method == "release") {
            try {
                segWorker.execute {
                    segmenter?.close()
                    segmenter = null
                    main.post { result.success(null) }
                }
            } catch (e: RejectedExecutionException) {
                result.success(null)
            }
            return
        }
        if (call.method != "mask") {
            result.notImplemented()
            return
        }
        val rgba = call.argument<ByteArray>("rgba")
        val w = call.argument<Int>("width") ?: 0
        val h = call.argument<Int>("height") ?: 0
        if (rgba == null || w <= 0 || h <= 0 || w > MAX_SIDE || h > MAX_SIDE || rgba.size != w * h * 4) {
            result.error("bad_args", "rgba, width and height do not match", null)
            return
        }
        try {
            segWorker.execute {
                val t0 = SystemClock.elapsedRealtimeNanos()
                var bitmap: Bitmap? = null
                // False while ML Kit may still read the bitmap.
                var ended = true
                try {
                    val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                    bitmap = bmp
                    // ARGB_8888 is stored as R, G, B, A bytes: the same order as the input.
                    bmp.copyPixelsFromBuffer(ByteBuffer.wrap(rgba))
                    val client = segmenter ?: SubjectSegmentation.getClient(
                        SubjectSegmenterOptions.Builder().enableForegroundConfidenceMask().build()
                    ).also { segmenter = it }
                    val t1 = SystemClock.elapsedRealtimeNanos()
                    // A cut that never ends (a Play services module install that hangs)
                    // must not hold the live loop and the queue behind it for good: after
                    // CUT_TIMEOUT_S it is a failed cut, and Dart goes on without it.
                    ended = false
                    val found = Tasks.await(
                        client.process(InputImage.fromBitmap(bmp, 0)),
                        CUT_TIMEOUT_S,
                        TimeUnit.SECONDS,
                    )
                    ended = true
                    val t2 = SystemClock.elapsedRealtimeNanos()
                    val conf = found.foregroundConfidenceMask
                    if (conf == null) {
                        main.post { result.success(null) }
                        return@execute
                    }
                    conf.rewind()
                    val n = minOf(w * h, conf.remaining())
                    val mask = ByteArray(w * h)
                    for (i in 0 until n) {
                        mask[i] = (conf.get().coerceIn(0f, 1f) * 255f + 0.5f).toInt().toByte()
                    }
                    val t3 = SystemClock.elapsedRealtimeNanos()
                    val reply = mapOf(
                        "mask" to mask,
                        "modelMs" to ((t2 - t1) / 1_000_000).toInt(),
                        "totalMs" to ((t3 - t0) / 1_000_000).toInt(),
                    )
                    main.post { result.success(reply) }
                } catch (e: TimeoutException) {
                    main.post { result.error("segmenter", "TimeoutException: no cut in $CUT_TIMEOUT_S s", null) }
                } catch (e: Throwable) {
                    // The task itself failed: ML Kit is done with the bitmap.
                    if (e is ExecutionException) ended = true
                    val cause = if (e is ExecutionException) e.cause ?: e else e
                    val text = "${cause.javaClass.simpleName}: ${cause.message}"
                    main.post { result.error("segmenter", text, null) }
                } finally {
                    // A cut that timed out is not cancelled, and reading a recycled bitmap crashes in
                    // native code: then the garbage collector takes it.
                    if (ended) bitmap?.recycle()
                }
            }
        } catch (e: RejectedExecutionException) {
            result.error("segmenter", "The activity is closing.", null)
        }
    }

    /** The phone's "High contrast text". Apps may ask from Android 16 (API 36); older phones say no. */
    private fun highContrastText(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA &&
            getSystemService(AccessibilityManager::class.java)?.isHighContrastTextEnabled == true

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        if (!folderCopy.onActivityResult(requestCode, resultCode, data)) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        segWorker.execute {
            segmenter?.close()
            segmenter = null
        }
        segWorker.shutdown()
        worker.shutdown()
        pictureWorker.shutdown()
        folderWorker.shutdown()
        super.onDestroy()
    }

    companion object {
        /** How long one live cut may take before it counts as failed. */
        const val CUT_TIMEOUT_S = 3L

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
