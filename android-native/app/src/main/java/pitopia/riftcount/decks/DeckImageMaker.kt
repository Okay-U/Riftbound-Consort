package pitopia.riftcount.decks

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import java.io.ByteArrayOutputStream
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import pitopia.riftcount.cards.Card
import pitopia.riftcount.cards.CardImages
import pitopia.riftcount.data.Decklist
import pitopia.riftcount.platform.Share
import pitopia.riftcount.score.LegendArt

/**
 * Export's "Share as image" (iOS DeckImageMaker): loads every picture of the deck image through the card image
 * cache (the deck screen showed most of them already), draws [DeckImage] and writes the PNG for the share sheet.
 */
object DeckImageMaker {
    /** Card pictures that did not load: the image would show their names on dark cards instead. */
    class Missing(val names: List<String>) : Exception("No picture for ${names.joinToString()}")

    /**
     * The PNG, named after the deck. [onProgress] hears pictures loaded and wanted, on the caller's thread (the main
     * one from the UI). The splash is a nice-to-have: without it the legend's glow stands in.
     */
    suspend fun make(context: Context, deck: Decklist, index: Map<String, Card>, onProgress: (Int, Int) -> Unit): File {
        val wanted = DeckImage.pictures(deck, index).distinctBy { it.second }
        val splashUrl = deck.legend?.cardName?.let(LegendArt::url)
        val urls = wanted.map { it.second } + listOfNotNull(splashUrl)
        onProgress(0, urls.size)
        var done = 0
        val loaded: Map<String, Bitmap> = coroutineScope {
            urls.map { url ->
                async {
                    val picture = CardImages.load(url)?.asAndroidBitmap()
                    done += 1
                    onProgress(done, urls.size)
                    picture?.let { url to it }
                }
            }.awaitAll().filterNotNull().toMap()
        }
        val missing = wanted.filter { it.second !in loaded }.map { it.first }.sorted()
        if (missing.isNotEmpty()) throw Missing(missing)
        val png = withContext(Dispatchers.Default) {
            val image = DeckImage(context, deck, index, loaded, splashUrl?.let { loaded[it] }).draw()
            try {
                val out = ByteArrayOutputStream()
                check(image.compress(Bitmap.CompressFormat.PNG, 100, out)) { "PNG not written" }
                out.toByteArray()
            } finally {
                // Only the drawn image: the cards' pictures stay in the image cache.
                image.recycle()
            }
        }
        return withContext(Dispatchers.IO) { Share.write(context, png, "DeckImage", deck.name, "png") }
    }
}
