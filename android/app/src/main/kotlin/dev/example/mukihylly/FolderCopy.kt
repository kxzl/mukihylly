package dev.example.mukihylly

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.RejectedExecutionException

/**
 * The folder the user picks in the system picker (Storage Access Framework) for "Save a copy automatically".
 * The app never sees an account: it holds a persisted permission for one folder and writes plain files into it
 * through the content resolver. Drive, Dropbox or Nextcloud apps upload the files themselves.
 *
 * Errors reach Dart as a PlatformException: code "lost" when the permission or the folder is gone (the user
 * should pick again), code "failed" for anything else.
 */
class FolderCopy(private val activity: Activity, private val worker: ExecutorService) {
    private val main = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null

    private val resolver: ContentResolver get() = activity.contentResolver

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickFolder" -> pick(result)
            "stillAllowed", "list", "write", "delete", "release" -> background(call, result)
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

    /** Called from [MainActivity.onActivityResult]. Returns true when the result was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK) return false
        val result = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        try {
            resolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
            result.success(mapOf("uri" to uri.toString(), "name" to displayName(uri)))
        } catch (e: Exception) {
            result.error("failed", "The folder cannot be kept", null)
        }
        return true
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
        "write" -> write(
            tree,
            call.argument<String>("name")!!,
            call.argument<String>("path")!!,
            call.argument<Boolean>("replace") == true,
        )
        "delete" -> {
            val id = children(tree).firstOrNull { it.second == call.argument<String>("name") }?.first
            if (id != null) DocumentsContract.deleteDocument(resolver, documentUri(tree, id))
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

    private fun stillAllowed(tree: Uri): Boolean {
        val held = resolver.persistedUriPermissions.any { it.uri == tree && it.isWritePermission }
        if (!held) return false
        return try {
            children(tree)
            true
        } catch (e: Exception) {
            false
        }
    }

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

    /**
     * Copies the file at [path] into the folder as [name] and returns the name the new file got, or null if that
     * cannot be read. A file with that name is replaced only with [replace] (it is ours) and only if there is one
     * such file. The old file goes only after the new one is complete, so a failed write never leaves the folder
     * without today's copy.
     */
    private fun write(tree: Uri, name: String, path: String, replace: Boolean): String? {
        val before = children(tree)
        val same = before.filter { it.second == name }.map { it.first }
        val old = if (replace && same.size == 1) same else emptyList()
        // A provider may name the new file "name (1)" while another one of that name is there.
        var target = DocumentsContract.createDocument(resolver, treeDocumentUri(tree), "application/octet-stream", name)
            ?: throw FolderLost()
        val targetId = DocumentsContract.getDocumentId(target)
        // A provider may hand back an existing document instead of a new one: only our own may be written over.
        val existed = before.any { it.first == targetId }
        check(!existed || targetId in old) { "The name is taken" }
        try {
            resolver.openOutputStream(target, "wt")!!.use { out ->
                File(path).inputStream().use { it.copyTo(out) }
            }
        } catch (e: Throwable) {
            // Do not leave half a file that looks like a copy, but never delete the old copy itself.
            try {
                if (!existed) DocumentsContract.deleteDocument(resolver, target)
            } catch (ignored: Exception) {
            }
            throw e
        }
        for (id in old) {
            if (id == targetId) continue
            try {
                DocumentsContract.deleteDocument(resolver, documentUri(tree, id))
            } catch (ignored: Exception) {
                // Two copies of one day: both stay.
            }
        }
        if (old.isNotEmpty()) {
            try {
                if (documentName(target) != name) {
                    target = DocumentsContract.renameDocument(resolver, target, name) ?: target
                }
            } catch (ignored: Exception) {
                // The suffixed name still reads as a backup of that day.
            }
        }
        return documentName(target)
    }

    private fun documentName(document: Uri): String? = try {
        resolver.query(document, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
    } catch (e: Exception) {
        null
    }

    companion object {
        const val REQUEST_PICK = 4711
        const val CHANNEL = "dev.example.mukihylly/folder_copy"
    }
}
