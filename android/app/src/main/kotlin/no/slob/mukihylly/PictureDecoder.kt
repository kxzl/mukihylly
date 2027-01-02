package no.slob.mukihylly

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.util.concurrent.ExecutorService
import java.util.concurrent.RejectedExecutionException

/**
 * Decodes a picture that Dart needs the pixels of, upright and with its long side at most "maxSide". Flutter's own
 * way has two faults here: it decodes a HEIC at full size before it scales it (a 50 MP one takes 400 MB), and it
 * reads the pixels back from the graphics chip, which can freeze a phone (flutter/flutter#186573).
 *
 * The source is "path" or "bytes". "rgba" answers with straight (not premultiplied) pixels, "png" with a PNG of them.
 * "size" answers with the width and height of the picture at "path", from its header: nothing is decoded, and they
 * may be swapped for a turned photo.
 * Before Android 9 there is no [ImageDecoder]: the answer is null, and Dart lets Flutter do it. Flutter draws without
 * Vulkan there, and cannot read HEIC at all.
 */
class PictureDecoder(private val worker: ExecutorService) {
    private val main = Handler(Looper.getMainLooper())

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "rgba" && call.method != "png" && call.method != "size") {
            result.notImplemented()
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            result.success(null)
            return
        }
        val path = call.argument<String>("path")
        if (call.method == "size") {
            size(path, result)
            return
        }
        val bytes = call.argument<ByteArray>("bytes")
        val maxSide = call.argument<Int>("maxSide") ?: 0
        if ((path == null) == (bytes == null) || maxSide <= 0) {
            result.error("bad_args", "one of path and bytes, and maxSide", null)
            return
        }
        try {
            worker.execute {
                try {
                    val bitmap = if (path == null) {
                        // The app's own pictures, never HEIC.
                        decode(ImageDecoder.createSource(ByteBuffer.wrap(bytes!!)), maxSide)
                    } else {
                        load(path, maxSide)
                    }
                    val answer: Any = try {
                        if (call.method == "png") png(bitmap) else rgba(bitmap)
                    } finally {
                        bitmap.recycle()
                    }
                    main.post { send(answer, result) }
                } catch (e: Throwable) { // OutOfMemoryError included: a failed picture, not a dead app
                    main.post { result.error("failed", "${e.javaClass.simpleName}: ${e.message}", null) }
                }
            }
        } catch (e: RejectedExecutionException) {
            result.error("failed", "The activity is closing", null)
        }
    }

    private fun size(path: String?, result: MethodChannel.Result) {
        if (path == null) {
            result.error("bad_args", "path", null)
            return
        }
        try {
            worker.execute {
                try {
                    val bounds = boundsOf(path)
                    if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw IOException("No picture")
                    val answer = mapOf("width" to bounds.outWidth, "height" to bounds.outHeight)
                    main.post { result.success(answer) }
                } catch (e: Throwable) {
                    main.post { result.error("failed", "${e.javaClass.simpleName}: ${e.message}", null) }
                }
            }
        } catch (e: RejectedExecutionException) {
            result.error("failed", "The activity is closing", null)
        }
    }

    /**
     * The answer is copied twice on its way out. No memory for that is a failed picture too: Flutter makes the whole
     * message before it marks the call as answered, so the error is the first answer.
     */
    private fun send(answer: Any, result: MethodChannel.Result) {
        try {
            result.success(answer)
        } catch (e: OutOfMemoryError) {
            result.error("failed", "OutOfMemoryError: the answer", null)
        }
    }

    /**
     * The file at [path], upright, its long side at most [maxSide]. Also what [CleanPhoto] starts from.
     *
     * With [ownColours] a HEIC is not asked for in sRGB: the bitmap keeps the colour space of the file and says so.
     * Asking gives a Display P3 picture its own numbers labelled sRGB on Android 16, which looks pale. The caller
     * has to draw such a bitmap into an sRGB one.
     */
    @RequiresApi(Build.VERSION_CODES.P)
    fun load(path: String, maxSide: Int, ownColours: Boolean = false): Bitmap = when {
        boundsOf(path).outMimeType == HEIF -> decodeHeif(path, maxSide, ownColours)
        else -> decode(ImageDecoder.createSource(File(path)), maxSide)
    }

    /**
     * [load] for a phone before Android 9, which has no [ImageDecoder] and reads no HEIC. It turns the picture as
     * the EXIF of a JPEG says.
     */
    fun loadOld(path: String, maxSide: Int): Bitmap {
        val sampled = sampled(path, maxSide, BitmapFactory.Options())
        val matrix = Matrix()
        val scale = maxSide.toFloat() / maxOf(sampled.width, sampled.height)
        if (scale < 1) matrix.postScale(scale, scale)
        // First the turn, then the mirroring.
        when (orientationOf(path)) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.postRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.postRotate(270f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
        }
        return changed(sampled, matrix)
    }

    /** With a sample size that keeps the long side at [maxSide] or a little over. */
    private fun sampled(path: String, maxSide: Int, options: BitmapFactory.Options): Bitmap {
        val bounds = boundsOf(path)
        val longSide = maxOf(bounds.outWidth, bounds.outHeight)
        options.inSampleSize = 1
        while (longSide / (options.inSampleSize * 2) >= maxSide) options.inSampleSize *= 2
        return BitmapFactory.decodeFile(path, options) ?: throw IOException("No picture")
    }

    @RequiresApi(Build.VERSION_CODES.P)
    private fun decode(source: ImageDecoder.Source, maxSide: Int, ownColours: Boolean = false): Bitmap =
        ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            // In memory the app can read, and in the colours the app's pictures have.
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            if (!ownColours) decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
            val width = info.size.width
            val height = info.size.height
            val longSide = maxOf(width, height)
            if (longSide > maxSide) {
                val scale = maxSide.toDouble() / longSide
                decoder.setTargetSize(
                    Math.round(width * scale).toInt().coerceAtLeast(1),
                    Math.round(height * scale).toInt().coerceAtLeast(1),
                )
            }
        }

    /**
     * A HEIC needs what Flutter's own decoder does for it (flutter/flutter#176407, ImageDecoderHeifApi36Impl and
     * ImageDecoderHeifPre36Impl): before Android 16 [ImageDecoder] turns the picture but forgets to mirror it, and
     * on Android 16 it throws on some gain maps (HDR photos). Later versions need neither.
     */
    @RequiresApi(Build.VERSION_CODES.P)
    private fun decodeHeif(path: String, maxSide: Int, ownColours: Boolean): Bitmap {
        val source = ImageDecoder.createSource(File(path))
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.BAKLAVA) {
            return mirrored(decode(source, maxSide, ownColours), orientationOf(path))
        }
        if (Build.VERSION.SDK_INT > Build.VERSION_CODES.BAKLAVA) return decode(source, maxSide, ownColours)
        return try {
            decode(source, maxSide, ownColours)
        } catch (e: IOException) {
            mirrored(decodeWithFactory(path, maxSide, ownColours), orientationOf(path))
        }
    }

    /** With [BitmapFactory], which neither scales to a size nor turns the picture. */
    private fun decodeWithFactory(path: String, maxSide: Int, ownColours: Boolean): Bitmap {
        val options = BitmapFactory.Options()
        if (!ownColours) options.inPreferredColorSpace = ColorSpace.get(ColorSpace.Named.SRGB)
        val sampled = sampled(path, maxSide, options)
        val scale = maxSide.toFloat() / maxOf(sampled.width, sampled.height)
        val matrix = Matrix()
        if (scale < 1) matrix.postScale(scale, scale)
        matrix.postRotate(rotationOf(path).toFloat())
        return changed(sampled, matrix)
    }

    /** Only mirrors: the decoder has turned the picture. */
    private fun mirrored(bitmap: Bitmap, orientation: Int): Bitmap {
        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL, ExifInterface.ORIENTATION_TRANSVERSE -> matrix.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL, ExifInterface.ORIENTATION_TRANSPOSE -> matrix.setScale(1f, -1f)
            else -> return bitmap
        }
        return changed(bitmap, matrix)
    }

    /** [bitmap] through [matrix]; [bitmap] is freed when that makes a new one. */
    private fun changed(bitmap: Bitmap, matrix: Matrix): Bitmap {
        val out = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        if (out != bitmap) bitmap.recycle()
        return out
    }

    private fun boundsOf(path: String) =
        BitmapFactory.Options().apply {
            inJustDecodeBounds = true
            BitmapFactory.decodeFile(path, this)
        }

    private fun orientationOf(path: String): Int = try {
        ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
    } catch (e: IOException) {
        ExifInterface.ORIENTATION_NORMAL
    }

    /** How far the file says the picture is to be turned, in degrees. */
    private fun rotationOf(path: String): Int {
        val extractor = MediaExtractor()
        return try {
            extractor.setDataSource(path)
            (0 until extractor.trackCount).map(extractor::getTrackFormat)
                .firstOrNull { it.getString(MediaFormat.KEY_MIME)?.startsWith("image/") == true }
                ?.takeIf { it.containsKey(MediaFormat.KEY_ROTATION) }
                ?.getInteger(MediaFormat.KEY_ROTATION) ?: 0
        } catch (e: Exception) {
            0
        } finally {
            extractor.release()
        }
    }

    private fun png(bitmap: Bitmap): ByteArray {
        val out = ByteArrayOutputStream()
        check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)) { "No PNG" }
        return out.toByteArray()
    }

    private fun rgba(bitmap: Bitmap): Map<String, Any> {
        val width = bitmap.width
        val height = bitmap.height
        val out = ByteArray(width * height * 4)
        // getPixels gives straight colours.
        val row = IntArray(width)
        var at = 0
        for (y in 0 until height) {
            bitmap.getPixels(row, 0, width, 0, y, width, 1)
            for (argb in row) {
                out[at++] = (argb shr 16).toByte()
                out[at++] = (argb shr 8).toByte()
                out[at++] = argb.toByte()
                out[at++] = (argb ushr 24).toByte()
            }
        }
        return mapOf("rgba" to out, "width" to width, "height" to height)
    }

    companion object {
        const val CHANNEL = "no.slob.mukihylly/picture_decoder"
        private const val HEIF = "image/heif"
    }
}
