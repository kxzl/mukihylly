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
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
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
 * "Bring a copy back": it answers with the address of the chosen file, and "copyIn" copies that into the cache. No
 * permission is kept for either.
 *
 * Android may destroy the activity, and Dart with it, while one of these screens is open. The answer then comes to
 * a new activity with nobody waiting: it is kept in [late], and Dart asks for it with "takeLate" when it is up.
 *
 * Errors reach Dart as a PlatformException: code "lost" when the permission or the folder is gone (the user
 * should pick again), code "failed" for anything else.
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
            "openFile" -> open(result)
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

    private fun open(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("failed", "A picker is already open", null)
            return
        }
        // Any file: Android does not know the extension of a copy.
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
        pending = result
        try {
            activity.startActivityForResult(intent, REQUEST_OPEN)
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
     * Copies the file at [path] into the new, empty [document], and tells [result], or [late] when nobody waits.
     * A document that did not get the whole file is removed.
     */
    private fun save(document: Uri, path: String?, result: MethodChannel.Result?) {
        try {
            worker.execute {
                var opened = false
                val done = try {
                    File(path!!).inputStream().use { file ->
                        resolver.openOutputStream(document, "wt")!!.use { out ->
                            opened = true
                            file.copyTo(out)
                        }
                    }
                    true
                } catch (e: Throwable) {
                    try {
                        // The user may have chosen a file that was there: untouched, it stays.
                        if (opened || isEmpty(document)) DocumentsContract.deleteDocument(resolver, document)
                    } catch (ignored: Exception) {
                    }
                    false
                }
                if (result == null) {
                    late = mapOf("kind" to "save", "done" to done)
                } else {
                    main.post {
                        if (done) result.success(true) else result.error("failed", null, null)
                    }
                }
            }
        } catch (e: RejectedExecutionException) {
            result?.error("failed", "The activity is closing", null)
        }
    }

    private fun isEmpty(document: Uri): Boolean = resolver.openInputStream(document)!!.use { it.read() == -1 }

    /** Called from [MainActivity.onActivityResult]. Returns true when the result was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK && requestCode != REQUEST_SAVE && requestCode != REQUEST_OPEN) return false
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
     * Copies the chosen file into a folder of its own in the cache and answers with its path. The folder is named as
     * the file_selector plugin does, so picked_files.dart clears it.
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
        val copy = File(folder, "copy.mkh")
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
                folder.mkdirs()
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
                code = "failed"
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
        private const val STATE_SAVE_PATH = "folder_copy_save_path"
        const val CHANNEL = "no.slob.mukihylly/folder_copy"
    }
}
