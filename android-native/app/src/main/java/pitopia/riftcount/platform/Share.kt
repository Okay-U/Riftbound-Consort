package pitopia.riftcount.platform

import android.content.ClipData
import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

/** Files made to be shared (the proxy PDF, the deck image) and the system's share sheet that hands them on. */
object Share {
    /** [bytes] as [name].[ext] in the cache's shared/[folder] (res/xml/shared_files.xml), the folder's last file replaced. */
    fun write(context: Context, bytes: ByteArray, folder: String, name: String, ext: String): File {
        val dir = File(File(context.cacheDir, "shared"), folder)
        dir.deleteRecursively()
        check(dir.mkdirs() || dir.isDirectory) { "no folder for the file" }
        val safe = name.split('/', ':', '\\').joinToString("-").ifBlank { folder }
        return File(dir, "$safe.$ext").apply { writeBytes(bytes) }
    }

    /** The share sheet for [file]: print, save to Files or Drive, send; the receiving app may read it. */
    fun send(context: Context, file: File, mime: String, title: String) {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val send = Intent(Intent.ACTION_SEND)
            .setType(mime)
            .putExtra(Intent.EXTRA_STREAM, uri)
            .putExtra(Intent.EXTRA_TITLE, title)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // The clip lets the share sheet show a preview and passes the read grant on.
        send.clipData = ClipData.newUri(context.contentResolver, title, uri)
        context.startActivity(Intent.createChooser(send, title))
    }
}
