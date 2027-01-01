package no.slob.mukihylly

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread

/**
 * The folder the user picks in the system picker (Storage Access Framework) for "Save a copy automatically".
 * The app never sees an account: it holds a persisted permission for one folder and writes plain files into it
 * through the content resolver. Drive, Dropbox or Nextcloud apps upload the files themselves.
 *
 * "saveFile" is "Save on this phone": one file, written where the system's "save as" screen says. "openFile" is
 * "Bring a copy back": it answers with the address of the chosen file, and "copyIn" copies that into the cache.
 * "openPhoto" is the same for a picture. No permission is kept for any of them.
 *
 * Android may destroy the activity, and Dart with it, while one of these screens is open. The answer then comes to
 * a new activity with nobody waiting: it is kept in [late], and Dart asks for it with "takeLate" when it is up.
 *
 * Errors reach Dart as a PlatformException: code "lost" when the permission or the folder is gone (the user
 * should pick again), code "full" when "copyIn" found no space left, code "damaged" when "saveFile" could not give a
 * replaced file its old content back, code "failed" for anything else.
 */
class FolderCopy(private val activity: Activity, private val worker: ExecutorService) {
    private val main = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null

    /** The file a "saveFile" in progress writes. */
    private var savePath: String? = null

    /** What was chosen for a request whose activity was destroyed, until Dart takes it. */
    @Volatile
    private var late: Map<String, Any?>? = null

    private val resolver: ContentResolver get() = activity.contentResolver

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickFolder" -> pick(result)
            "saveFile" -> saveAs(call, result)
            // Any file: Android does not know the extension of a copy.
            "openFile" -> open("*/*", REQUEST_OPEN, result)
            "openPhoto" -> open("image/*", REQUEST_PHOTO, result)
            "takeLate" -> takeLate(result)
            "stillAllowed", "list", "write", "delete", "release" -> background(call, result)
            "copyIn" -> fetch(call, result)
            else -> result.notImplemented()
        }
    }

    private fun pick(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("failed", "A picker is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
        )
        pending = result
        try {
            activity.startActivityForResult(intent, REQUEST_PICK)
        } catch (e: Exception) { // no picker on this phone
            pending = null
            result.error("failed", "No folder picker", null)
        }
    }

    private fun open(type: String, request: Int, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("failed", "A picker is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(type)
        pending = result
        try {
            activity.startActivityForResult(intent, request)
        } catch (e: Exception) { // no picker on this phone
            pending = null
            result.error("failed", "No file picker", null)
        }
    }

    /** After the worker's other jobs, so a late "saveFile" has been written, or not, before Dart hears of it. */
    private fun takeLate(result: MethodChannel.Result) {
        try {
            worker.execute {
                val answer = late
                late = null
                main.post { result.success(answer) }
            }
        } catch (e: RejectedExecutionException) {
            result.success(null)
        }
    }

    /** The file of a "saveFile" in progress outlives the activity. */
    fun saveState(state: Bundle) = state.putString(STATE_SAVE_PATH, savePath)

    fun restoreState(state: Bundle?) {
        savePath = state?.getString(STATE_SAVE_PATH)
    }

    private fun saveAs(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val name = call.argument<String>("name")
        if (pending != null || path == null || name == null) {
            result.error("failed", "Cannot save now", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/octet-stream")
            .putExtra(Intent.EXTRA_TITLE, name)
        pending = result
        savePath = path
        try {
            activity.startActivityForResult(intent, REQUEST_SAVE)
        } catch (e: Exception) { // no picker on this phone
            pending = null
            savePath = null
            result.error("failed", "No save screen", null)
        }
    }

    /**
     * Writes the file at [path] into [document] and tells [result], or [late] when nobody waits. The document is
     * new and empty, or one the user agreed to replace.
     */
    private fun save(document: Uri, path: String?, result: MethodChannel.Result?) {
        try {
            worker.execute {
                val saved = synchronized(writing) { writeChosen(document, path) }
                if (result == null) {
                    late = mapOf("kind" to "save", "done" to (saved == Saved.DONE), "damaged" to (saved == Saved.DAMAGED))
                } else {
                    main.post {
                        when (saved) {
                            Saved.DONE -> result.success(true)
                            Saved.FAILED -> result.error("failed", null, null)
                            Saved.DAMAGED -> result.error("damaged", null, null)
                        }
                    }
                }
            }
        } catch (e: RejectedExecutionException) {
            result?.error("failed", "The activity is closing", null)
        }
    }

    /** How a "saveFile" ended. [DAMAGED]: not written, and the old content could not be put back. */
    private enum class Saved { DONE, FAILED, DAMAGED }

    /**
     * Writes the file at [path] into [document]. When that fails, a document that was empty is removed, and one with
     * content gets it back from a copy in the cache. Nothing is written before that copy is complete.
     */
    private fun writeChosen(document: Uri, path: String?): Saved {
        // Null when the provider does not say: the document may have content.
        val size = sizeOf(document)
        // A size of 0 is only a hint. Null when reading fails too: then the document is never removed.
        val readsEmpty = if (size == 0L) runCatching { isEmpty(document) }.getOrNull() else false
        val spare = File(File(activity.cacheDir, SPARE_FOLDER), UUID.randomUUID().toString())
        // The old content, once all of it is in [spare]. Held open: Android may empty the cache of a full phone,
        // and an open file can still be read then.
        var old: FileInputStream? = null
        var empty = readsEmpty == true
        var opened = false
        return try {
            File(path!!).inputStream().use { file ->
                if (!empty && readsEmpty != null) {
                    if (keep(document, size, spare) > 0) old = spare.inputStream() else empty = true
                }
                resolver.openOutputStream(document, "wt")!!.use { out ->
                    opened = true
                    file.copyTo(out)
                    sync(out)
                }
            }
            Saved.DONE
        } catch (e: Throwable) {
            var left = Saved.FAILED
            try {
                val before = old
                if (before != null) {
                    // Not opened and not empty: untouched.
                    if ((opened || isEmpty(document)) && !putBack(before, document)) left = Saved.DAMAGED
                } else if (empty || (size == null && !opened && isEmpty(document))) {
                    DocumentsContract.deleteDocument(resolver, document)
                }
            } catch (ignored: Throwable) {
                // The document stays.
            }
            left
        } finally {
            old?.close()
            spare.delete()
        }
    }

    /** Writes [old] into [document] again, with a second try. False when both failed. */
    private fun putBack(old: FileInputStream, document: Uri): Boolean {
        repeat(2) {
            try {
                old.channel.position(0)
                resolver.openOutputStream(document, "wt")!!.use { out ->
                    old.copyTo(out)
                    sync(out)
                }
                return true
            } catch (ignored: Throwable) {
            }
        }
        return false
    }

    /**
     * Waits until the bytes are stored. A full phone can take them all in a write and lose them after it, and only
     * this says so. Only "cannot sync this" passes: a pipe or a proxy descriptor answers EINVAL.
     */
    private fun sync(out: OutputStream) {
        val file = (out as? FileOutputStream)?.fd ?: return
        try {
            Os.fsync(file)
        } catch (e: ErrnoException) {
            if (e.errno !in NO_SYNC) throw e
        }
    }

    /** Copies the content of [document] into [into], and throws unless all of it came. Returns how much that was. */
    private fun keep(document: Uri, size: Long?, into: File): Long {
        into.parentFile!!.mkdirs()
        return resolver.openAssetFileDescriptor(document, "r")!!.use { descriptor ->
            descriptor.createInputStream().use { input ->
                val count = into.outputStream().use { out ->
                    val copied = input.copyTo(out)
                    sync(out)
                    copied
                }
                // A provider that streams may end early and say so here.
                val source = descriptor.parcelFileDescriptor
                if (source.canDetectErrors()) source.checkError()
                check(size == null || count >= size) { "Only a part of the document came" }
                check(into.length() == count) { "Only a part of the document is kept" }
                count
            }
        }
    }

    private fun sizeOf(document: Uri): Long? = try {
        resolver.query(document, arrayOf(OpenableColumns.SIZE), null, null, null)?.use {
            val column = it.getColumnIndex(OpenableColumns.SIZE)
            if (column < 0 || !it.moveToFirst() || it.isNull(column)) null else it.getLong(column).takeIf { n -> n >= 0 }
        }
    } catch (e: Exception) {
        null
    }

    private fun isEmpty(document: Uri): Boolean = resolver.openInputStream(document)!!.use { it.read() == -1 }

    /**
     * Removes the spare copies of a save that the app was killed in the middle of. Only the first call of a process
     * does it, before any save can run, so a copy in use is never removed.
     */
    fun sweepSpares() {
        if (swept) return
        swept = true
        File(activity.cacheDir, SPARE_FOLDER).deleteRecursively()
    }

    /** Called from [MainActivity.onActivityResult]. Returns true when the result was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode !in setOf(REQUEST_PICK, REQUEST_SAVE, REQUEST_OPEN, REQUEST_PHOTO)) return false
        // Null when the activity was destroyed while the screen was open.
        val result = pending
        pending = null
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        when (requestCode) {
            REQUEST_SAVE -> {
                val path = savePath
                savePath = null
                if (uri == null) result?.success(false) else save(uri, path, result)
            }
            REQUEST_OPEN -> when {
                result != null -> result.success(uri?.toString())
                uri != null -> late = mapOf("kind" to "open", "uri" to uri.toString())
            }
            // Not kept for later: the page that asked for the photo is gone.
            REQUEST_PHOTO -> result?.success(uri?.toString())
            else -> if (uri == null) result?.success(null) else picked(uri, result)
        }
        return true
    }

    private fun picked(uri: Uri, result: MethodChannel.Result?) {
        val folder = try {
            resolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
            mapOf("uri" to uri.toString(), "name" to displayName(uri))
        } catch (e: Exception) {
            null
        }
        when {
            // With no "uri" the folder cannot be kept.
            result == null -> late = mapOf("kind" to "folder") + folder.orEmpty()
            folder != null -> result.success(folder)
            else -> result.error("failed", "The folder cannot be kept", null)
        }
    }

    private fun background(call: MethodCall, result: MethodChannel.Result) {
        val uriText = call.argument<String>("uri")
        if (uriText == null) {
            result.error("failed", "uri missing", null)
            return
        }
        try {
            worker.execute {
                var code: String? = null
                var value: Any? = null
                try {
                    value = perform(call, Uri.parse(uriText))
                } catch (e: SecurityException) {
                    code = "lost"
                } catch (e: FolderLost) {
                    code = "lost"
                } catch (e: Throwable) {
                    code = "failed"
                }
                val failure = code
                val answer = value
                main.post {
                    if (failure == null) result.success(answer) else result.error(failure, null, null)
                }
            }
        } catch (e: RejectedExecutionException) {
            result.error("failed", "The activity is closing", null)
        }
    }

    private class FolderLost : Exception()

    private fun perform(call: MethodCall, tree: Uri): Any? = when (call.method) {
        "stillAllowed" -> stillAllowed(tree)
        "list" -> children(tree).map { it.second }
        "write" -> {
            write(tree, call.argument<String>("name")!!, call.argument<String>("path")!!)
            true
        }
        "delete" -> {
            val name = call.argument<String>("name")!!
            val id = only(children(tree), name)
            if (id != null) deleteNamed(tree, id, name)
            true
        }
        "release" -> {
            try {
                resolver.releasePersistableUriPermission(tree, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            } catch (e: Exception) {
                // Nothing to give back.
            }
            true
        }
        else -> throw IllegalArgumentException(call.method)
    }

    /**
     * Copies the chosen file into a folder of its own in the cache, as "name", and answers with its path. The folder
     * is named as the file_selector plugin does, so picked_files.dart clears it.
     *
     * A cloud provider may be slow or hang, so this has a thread of its own. After [STALL_MS] with no data (not a
     * limit on the whole time) the answer is the error "stalled" and the thread is left behind.
     */
    private fun fetch(call: MethodCall, result: MethodChannel.Result) {
        val uriText = call.argument<String>("uri")
        if (uriText == null) {
            result.error("failed", "uri missing", null)
            return
        }
        val folder = File(activity.cacheDir, UUID.randomUUID().toString())
        val copy = File(folder, call.argument<String>("name") ?: "copy.mkh")
        val signal = CancellationSignal()
        // Set on the main thread only, by whoever answers first.
        var answered = false
        val givenUp = AtomicBoolean()
        val giveUp = Runnable {
            answered = true
            givenUp.set(true)
            signal.cancel()
            result.error("stalled", null, null)
        }
        main.postDelayed(giveUp, STALL_MS)
        thread {
            var code: String? = null
            try {
                // Not mkdirs(): this one says why it failed.
                Os.mkdir(folder.path, 448) // 0700
                resolver.openAssetFileDescriptor(Uri.parse(uriText), "r", signal)!!.createInputStream().use { input ->
                    copy.outputStream().use { out ->
                        val buffer = ByteArray(64 * 1024)
                        while (!givenUp.get()) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            out.write(buffer, 0, count)
                            main.removeCallbacks(giveUp)
                            main.postDelayed(giveUp, STALL_MS)
                        }
                    }
                }
            } catch (e: SecurityException) {
                code = "lost"
            } catch (e: Throwable) {
                code = if (noSpace(e)) "full" else "failed"
            }
            val failure = code
            main.post {
                main.removeCallbacks(giveUp)
                if (answered || failure != null) folder.deleteRecursively()
                if (answered) return@post
                answered = true
                if (failure == null) result.success(copy.path) else result.error(failure, null, null)
            }
        }
    }

    private fun noSpace(error: Throwable): Boolean =
        generateSequence(error) { it.cause }.any { it is ErrnoException && it.errno == OsConstants.ENOSPC }

    /** Only the permission: an offline provider is a failed write, not a lost folder. */
    private fun stillAllowed(tree: Uri): Boolean =
        resolver.persistedUriPermissions.any { it.uri == tree && it.isWritePermission }

    private fun treeDocumentUri(tree: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))

    private fun documentUri(tree: Uri, id: String): Uri = DocumentsContract.buildDocumentUriUsingTree(tree, id)

    private fun displayName(tree: Uri): String? = try {
        resolver.query(
            treeDocumentUri(tree),
            arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { if (it.moveToFirst()) it.getString(0) else null }
    } catch (e: Exception) {
        null
    }

    /** The (document id, display name) of the files in the picked folder. A missing folder is [FolderLost]. */
    private fun children(tree: Uri): List<Pair<String, String>> {
        val parent = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val out = ArrayList<Pair<String, String>>()
        val cursor = resolver.query(
            parent,
            arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null,
            null,
            null,
        ) ?: throw FolderLost()
        cursor.use {
            while (it.moveToNext()) out.add(Pair(it.getString(0), it.getString(1)))
        }
        return out
    }

    /** The id of the one file named [name], or null for none or several: of two, neither is touched. */
    private fun only(files: List<Pair<String, String>>, name: String): String? =
        files.filter { it.second == name }.map { it.first }.singleOrNull()

    /** Deletes the document [id] if it still has exactly the name [name]. */
    private fun deleteNamed(tree: Uri, id: String, name: String) {
        val document = documentUri(tree, id)
        if (documentName(document) == name) DocumentsContract.deleteDocument(resolver, document)
    }

    /**
     * Copies the file at [path] into the folder as [name], replacing a file of that name. The names carry this
     * install's tag (see folder_copy.dart), so such a file is our own. Where the provider makes a new document, the
     * old one goes only after the new one is complete. Some providers (Nextcloud) hand back the existing document
     * instead: it is then written in place, and a failed write can leave that day's copy cut off.
     */
    private fun write(tree: Uri, name: String, path: String) {
        val before = children(tree)
        val old = only(before, name)
        // A provider may name the new file "name (1)" while the old one is there.
        val target = DocumentsContract.createDocument(resolver, treeDocumentUri(tree), "application/octet-stream", name)
            ?: throw FolderLost()
        val targetId = DocumentsContract.getDocumentId(target)
        val existed = before.any { it.first == targetId }
        check(!existed || documentName(target) == name) { "Not our document" }
        try {
            resolver.openOutputStream(target, "wt")!!.use { out ->
                File(path).inputStream().use { it.copyTo(out) }
                // Before the old copy goes: a full phone can lose what it took without an error.
                sync(out)
            }
        } catch (e: Throwable) {
            // Do not leave half a file that looks like a copy, but never delete one that was there before.
            try {
                if (!existed) DocumentsContract.deleteDocument(resolver, target)
            } catch (ignored: Exception) {
            }
            throw e
        }
        if (old == null || old == targetId) return
        try {
            deleteNamed(tree, old, name)
        } catch (ignored: Exception) {
            // Two copies of one day: both stay.
        }
        try {
            if (documentName(target) != name) DocumentsContract.renameDocument(resolver, target, name)
        } catch (ignored: Exception) {
            // The suffixed name still reads as a backup of that day.
        }
    }

    private fun documentName(document: Uri): String? = try {
        resolver.query(document, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
    } catch (e: Exception) {
        null
    }

    companion object {
        /** How long a file being fetched may give no data. */
        private const val STALL_MS = 120_000L
        const val REQUEST_PICK = 4711
        const val REQUEST_SAVE = 4712
        const val REQUEST_OPEN = 4713
        const val REQUEST_PHOTO = 4714
        private const val STATE_SAVE_PATH = "folder_copy_save_path"

        /** In the cache: what a replaced document held, while it is written. */
        private const val SPARE_FOLDER = "replaced_copy"
        private var swept = false

        /** What fsync answers for a target that has no sync. Any other error may mean lost data. */
        private val NO_SYNC =
            setOf(OsConstants.EINVAL, OsConstants.EROFS, OsConstants.ENOSYS, OsConstants.EOPNOTSUPP)

        /** One "saveFile" writes at a time, also when a new activity saves while the old one still writes. */
        private val writing = Any()
        const val CHANNEL = "no.slob.mukihylly/folder_copy"
    }
}
