package no.slob.mukihylly

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorSpace
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.RandomAccessFile
import java.util.concurrent.ExecutorService
import java.util.concurrent.RejectedExecutionException
import kotlin.math.pow

/**
 * Makes the copy of a photo that the user sends to us. The copy is a new JPEG made from the pixels alone, so nothing
 * hidden in the original comes along: no position, EXIF, XMP, maker note, thumbnail, motion video, gain map or
 * comment. Dart checks the markers of the result before it may leave the phone (`lib/logic/jpeg_check.dart`).
 *
 * No answer and no error holds a path or a message of an exception: they can name the user's file.
 */
class CleanPhoto(private val decoder: PictureDecoder, private val worker: ExecutorService) {
    private val main = Handler(Looper.getMainLooper())

    private class Refused(val code: String) : Exception()

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "clean") {
            result.notImplemented()
            return
        }
        val inPath = call.argument<String>("inPath")
        val outPath = call.argument<String>("outPath")
        val maxSide = call.argument<Int>("maxSide") ?: 0
        val minSide = call.argument<Int>("minSide") ?: 0
        val maxBytes = call.argument<Int>("maxBytes") ?: 0
        if (inPath == null || outPath == null || maxSide <= 0 || minSide <= 0 || maxBytes <= 0) {
            result.error("bad_args", null, null)
            return
        }
        try {
            worker.execute {
                try {
                    val size = clean(inPath, File(outPath), maxSide, minSide, maxBytes)
                    main.post { result.success(size) }
                } catch (e: Refused) {
                    main.post { result.error(e.code, null, null) }
                } catch (e: Throwable) { // OutOfMemoryError included: a refused photo, not a dead app
                    main.post { result.error("failed", e.javaClass.simpleName, null) }
                }
            }
        } catch (e: RejectedExecutionException) {
            result.error("failed", null, null)
        }
    }

    private fun clean(inPath: String, out: File, maxSide: Int, minSide: Int, maxBytes: Int): Map<String, Int> {
        // Dart gave up and deleted the folder: no decode for nothing, which My photo would wait behind.
        if (out.parentFile?.isDirectory != true) throw Refused("failed")
        val picture = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            // In the file's own colours: onWhite converts them when it draws.
            decoder.load(inPath, maxSide, ownColours = true)
        } else {
            decoder.loadOld(inPath, maxSide)
        }
        val flat = try {
            if (minOf(picture.width, picture.height) < minSide) throw Refused("too_small")
            if (maxOf(picture.width, picture.height) > maxSide) throw Refused("failed")
            onWhite(picture)
        } finally {
            picture.recycle()
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && isUnreadP3(inPath)) p3ToSrgb(flat)
            write(flat, out, maxBytes)
            return mapOf("width" to flat.width, "height" to flat.height)
        } finally {
            flat.recycle()
        }
    }

    /**
     * A new sRGB picture with [picture] drawn on white: a JPEG has no transparency, and would turn it black. Drawing
     * converts the colours of a Display P3 picture. Being new, the result has no gain map, which Android would write
     * as a second picture into the JPEG.
     */
    private fun onWhite(picture: Bitmap): Bitmap {
        val flat = Bitmap.createBitmap(picture.width, picture.height, Bitmap.Config.ARGB_8888)
        Canvas(flat).apply {
            drawColor(Color.WHITE)
            // Into a rectangle: drawn at a point, it would be scaled by the bitmaps' densities.
            drawBitmap(picture, null, Rect(0, 0, flat.width, flat.height), null)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) flat.gainmap = null
        return flat
    }

    private fun write(picture: Bitmap, out: File, maxBytes: Int) {
        val part = File("${out.path}.part")
        try {
            for (quality in QUALITIES) {
                part.outputStream().use {
                    if (!picture.compress(Bitmap.CompressFormat.JPEG, quality, it)) throw IOException("No JPEG")
                }
                if (part.length() <= maxBytes) {
                    if (!part.renameTo(out)) throw IOException("Not renamed")
                    return
                }
            }
            throw Refused("too_large")
        } finally {
            part.delete()
        }
    }

    /**
     * True for a Display P3 HEIC that the phone's decoder takes for sRGB, seen with a colour box that gives numbers
     * instead of a profile: the pixels then hold the P3 numbers and nothing says so. Where the decoder reports the
     * profile (an iPhone's ICC profile), the bitmap is tagged with it and [onWhite] converts. JPEG profiles are
     * always read.
     */
    @RequiresApi(Build.VERSION_CODES.P)
    private fun isUnreadP3(path: String): Boolean {
        val bounds = BitmapFactory.Options().apply {
            inJustDecodeBounds = true
            BitmapFactory.decodeFile(path, this)
        }
        if (bounds.outMimeType != "image/heif" && bounds.outMimeType != "image/heic") return false
        val seen = bounds.outColorSpace
        if (seen != null && seen != ColorSpace.get(ColorSpace.Named.SRGB)) return false
        return namesP3(headOf(path))
    }

    private fun headOf(path: String): ByteArray = RandomAccessFile(path, "r").use {
        val head = ByteArray(minOf(it.length(), HEAD_BYTES).toInt())
        it.readFully(head)
        head
    }

    /**
     * Whether the first colour box ("colr") of a HEIC says Display P3: by its ICC profile's name, or as numbers
     * with the sRGB curve. The first one is the picture's own. A later one can belong to a gain map, which may say
     * P3 beside an sRGB picture.
     */
    private fun namesP3(head: ByteArray): Boolean {
        // One char for each byte, so a text search finds byte sequences.
        val text = String(head, Charsets.ISO_8859_1)
        val at = text.indexOf("colr", 4)
        if (at < 0 || at + 12 > head.size) return false
        fun number(from: Int) = ((head[from].toInt() and 0xff) shl 8) or (head[from + 1].toInt() and 0xff)
        return when (text.substring(at + 4, at + 8)) {
            // Primaries 12 is P3, transfer 13 the sRGB curve.
            "nclx" -> number(at + 8) == 12 && number(at + 10) == 13
            "prof", "rICC" -> {
                val size = (number(at - 4) shl 16) or number(at - 2)
                if (size <= 12 || size > text.length - (at - 4)) return false
                val profile = text.substring(at + 8, at - 4 + size)
                val wide = String("Display P3".toByteArray(Charsets.UTF_16BE), Charsets.ISO_8859_1)
                profile.contains("Display P3") || profile.contains(wide)
            }
            else -> false
        }
    }

    /**
     * Display P3 numbers to sRGB, in place. Both use the sRGB curve; between them is one matrix on the linear
     * values. Colours that sRGB does not have are clipped.
     */
    private fun p3ToSrgb(picture: Bitmap) {
        val linear = FloatArray(256) {
            val v = it / 255f
            if (v <= 0.04045f) v / 12.92f else ((v + 0.055f) / 1.055f).pow(2.4f)
        }
        val steps = 4095
        val encoded = IntArray(steps + 1) {
            val v = it.toFloat() / steps
            val e = if (v <= 0.0031308f) v * 12.92f else 1.055f * v.pow(1 / 2.4f) - 0.055f
            (e * 255f + 0.5f).toInt()
        }
        fun out(v: Float) = encoded[(v.coerceIn(0f, 1f) * steps + 0.5f).toInt()]
        val row = IntArray(picture.width)
        for (y in 0 until picture.height) {
            picture.getPixels(row, 0, row.size, 0, y, row.size, 1)
            for (x in row.indices) {
                val r = linear[(row[x] shr 16) and 0xff]
                val g = linear[(row[x] shr 8) and 0xff]
                val b = linear[row[x] and 0xff]
                row[x] = Color.rgb(
                    out(1.2249401f * r - 0.2249402f * g),
                    out(-0.0420569f * r + 1.0420571f * g),
                    out(-0.0196376f * r - 0.0786361f * g + 1.0982735f * b),
                )
            }
            picture.setPixels(row, 0, row.size, 0, y, row.size, 1)
        }
    }

    companion object {
        const val CHANNEL = "no.slob.mukihylly/clean_photo"

        /** Tried in this order until the file is small enough. */
        private val QUALITIES = intArrayOf(95, 90, 85)

        /** Where the colour box of a HEIC is looked for: its description stands at the start of the file. */
        private const val HEAD_BYTES = 1L shl 20
    }
}
