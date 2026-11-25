package pitopia.riftcount.proxies

import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.serialization.SerializationException
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import pitopia.riftcount.cards.Card
import pitopia.riftcount.data.DecklistEntry
import pitopia.riftcount.data.Prefs

/**
 * Cards to print as proxies (Okay 2026-11-24, iOS ProxyListStore): put on from a card's Add to deck sheet next to
 * the shortlist, printed from the Decks tab's Proxy list. Copies per card, in the order added, kept across launches.
 */
object ProxyList {
    const val MAX_COPIES = 12
    private const val KEY = "native.proxyList"
    private val serializer = ListSerializer(DecklistEntry.serializer())
    private val json = Json { ignoreUnknownKeys = true }

    var entries by mutableStateOf(read())
        private set

    val total get() = entries.sumOf { it.count }

    fun count(id: String) = entries.firstOrNull { it.cardId == id }?.count ?: 0

    /** One copy more, up to [MAX_COPIES]; a new card goes to the end. */
    fun add(card: Card) {
        val now = count(card.id)
        if (now >= MAX_COPIES) return
        entries = if (now == 0) entries + DecklistEntry(card.id, card.name, 1) else entries.map { if (it.cardId == card.id) it.copy(count = now + 1) else it }
        save()
    }

    /** One copy less; the last one takes the card off. */
    fun remove(card: Card) {
        entries = entries.mapNotNull { if (it.cardId != card.id) it else it.copy(count = it.count - 1).takeIf { e -> e.count > 0 } }
        save()
    }

    fun clear() {
        entries = emptyList()
        save()
    }

    private fun read(): List<DecklistEntry> = try {
        json.decodeFromString(serializer, Prefs.string(KEY, "[]"))
    } catch (e: SerializationException) {
        Log.w("ProxyList", "proxy list unreadable, starting empty", e)
        emptyList()
    } catch (e: IllegalArgumentException) {
        Log.w("ProxyList", "proxy list unreadable, starting empty", e)
        emptyList()
    }

    private fun save() = Prefs.put(KEY, json.encodeToString(serializer, entries))
}
