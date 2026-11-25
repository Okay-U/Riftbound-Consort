package pitopia.riftcount.proxies

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext

/** A card to print: its picture loads once however many copies the sheet holds. */
data class ProxySource(val id: String, val name: String, val image: String)

/**
 * Card pictures for a proxy sheet (iOS ProxyPictures.swift). Riot's image CDN sends each as a JPEG of at most
 * 1040 px on its long side (300 dpi at 63 × 88 mm, about 180 KB instead of the 780 KB PNG); a picture that still
 * arrives in another format is made a JPEG here.
 */
object ProxyPictures {
    /** The cards whose picture could not be loaded, by name. */
    class Missing(val names: List<String>) : Exception("No picture for ${names.joinToString()}")

    private const val TAG = "Proxies"
    private const val PARALLEL = 4
    private val SIZE = linkedMapOf("w" to "1040", "h" to "1040", "fit" to "max", "fm" to "jpg", "q" to "90")

    /** The CDN's JPEG, shrunk to print size but never enlarged; pictures from elsewhere stay as they are. */
    fun printUrl(url: String): String {
        val query = url.indexOf('?')
        val base = if (query < 0) url else url.substring(0, query)
        if (!base.substringAfter("://").substringBefore('/').endsWith("rgpub.io")) return url
        val kept = if (query < 0) emptyList() else url.substring(query + 1).split('&').filter { it.isNotEmpty() && it.substringBefore('=') !in SIZE }
        return base + "?" + (kept + SIZE.map { "${it.key}=${it.value}" }).joinToString("&")
    }

    /**
     * Each card's picture by card id, [PARALLEL] at a time; [onProgress] hears how many are done (on the caller's
     * thread, the main one from the UI). Throws [Missing] when any picture could not be loaded, so no sheet goes
     * out with a hole in it.
     */
    suspend fun load(cards: List<ProxySource>, onProgress: (Int) -> Unit = {}): Map<String, ProxyPicture> = coroutineScope {
        val gate = Semaphore(PARALLEL)
        var done = 0
        val got = cards.distinctBy { it.id }.map { card ->
            async {
                val picture = gate.withPermit { fetch(card) }
                done += 1
                onProgress(done)
                card to picture
            }
        }.awaitAll()
        val missing = got.filter { it.second == null }.map { it.first.name }.sorted()
        if (missing.isNotEmpty()) throw Missing(missing)
        got.mapNotNull { (card, picture) -> picture?.let { card.id to it } }.toMap()
    }

    private suspend fun fetch(card: ProxySource): ProxyPicture? = withContext(Dispatchers.IO) {
        try {
            val conn = URL(printUrl(card.image)).openConnection() as HttpURLConnection
            try {
                conn.connectTimeout = 15_000
                conn.readTimeout = 30_000
                if (conn.responseCode !in 200..299) {
                    Log.w(TAG, "proxy picture ${card.id}: HTTP ${conn.responseCode}")
                    return@withContext null
                }
                val bytes = conn.inputStream.use { it.readBytes() }
                ProxyPicture.of(card.id, bytes) ?: jpeg(bytes)?.let { ProxyPicture.of(card.id, it) }
                    ?: null.also { Log.w(TAG, "proxy picture ${card.id} is no picture Android reads") }
            } finally {
                conn.disconnect()
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w(TAG, "proxy picture ${card.id} failed", e)
            null
        }
    }

    /** Any picture BitmapFactory reads, as a JPEG. */
    private fun jpeg(bytes: ByteArray): ByteArray? {
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
        val out = ByteArrayOutputStream()
        val ok = bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)
        bitmap.recycle()
        return if (ok) out.toByteArray() else null
    }
}
