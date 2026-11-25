package pitopia.riftcount.proxies

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import pitopia.riftcount.cards.Card
import pitopia.riftcount.cards.CardStyle
import pitopia.riftcount.data.Decklist
import pitopia.riftcount.data.DecklistEntry
import pitopia.riftcount.decks.GroupLabel
import pitopia.riftcount.decks.Mini
import pitopia.riftcount.decks.PickRow
import pitopia.riftcount.decks.SheetText
import pitopia.riftcount.decks.SheetTitle
import pitopia.riftcount.decks.SmallButton
import pitopia.riftcount.platform.Haptic
import pitopia.riftcount.platform.haptic
import pitopia.riftcount.ui.common.Sheet
import pitopia.riftcount.ui.common.ToastHost
import pitopia.riftcount.ui.common.Toaster

private class Zone(val key: String, val title: String, val entries: List<DecklistEntry>)

/**
 * "Print proxies" from a deck's banner (Okay 2026-11-24, iOS DeckProxySheet): every card by zone with its picture;
 * nothing is ticked at first (Okay), All and None set every tick. A ticked card prints as many copies as the deck holds.
 */
@Composable
fun DeckProxySheet(deck: Decklist, index: Map<String, Card>, onDismiss: () -> Unit) {
    val toaster = remember { Toaster() }
    val view = LocalView.current
    var picked by remember { mutableStateOf(emptySet<String>()) }
    val zones = remember(deck, index) { zones(deck, index) }
    Sheet("Print proxies", onDismiss, overlay = { ToastHost(toaster) }, footer = {
        ProxyPrintBar(sources(zones, picked, index), "${deck.name} proxies", toaster::show)
    }) {
        BasicText("Print proxies", style = SheetTitle)
        BasicText("Tick the cards you need as proxies. Each prints as many copies as the deck holds.", Modifier.padding(top = 4.dp), style = SheetText)
        Row(Modifier.padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SmallButton("All") { picked = zones.flatMap { z -> z.entries.filter { printable(it, index) }.map { key(z, it) } }.toSet() }
            SmallButton("None") { picked = emptySet() }
        }
        zones.forEach { zone ->
            Row(Modifier.fillMaxWidth().padding(top = 18.dp, bottom = 8.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                GroupLabel(zone.title)
                GroupLabel("${zone.entries.sumOf { it.count }}")
            }
            zone.entries.forEach { entry ->
                val card = index[entry.cardId]
                val k = key(zone, entry)
                val canPrint = printable(entry, index)
                val what = if (card != null && canPrint) CardStyle.kind(card) else "No picture to print"
                PickRow(
                    card?.name ?: entry.cardName, "${entry.count} ${if (entry.count == 1) "copy" else "copies"} · $what", k in picked,
                    Modifier.graphicsLayer { alpha = if (canPrint) 1f else 0.4f },
                    leading = { Mini(card) },
                ) {
                    if (!canPrint) return@PickRow
                    picked = if (k in picked) picked - k else picked + k
                    view.haptic(Haptic.Tick)
                }
            }
        }
    }
}

private fun key(zone: Zone, entry: DecklistEntry) = "${zone.key}:${entry.cardId}"

private fun printable(entry: DecklistEntry, index: Map<String, Card>) = index[entry.cardId]?.media?.imageUrl != null

/** The deck's zones in table order; main deck and sideboard by energy, then name, as the deck screen lists them. */
private fun zones(deck: Decklist, index: Map<String, Card>): List<Zone> {
    val byEnergy = compareBy<DecklistEntry>({ index[it.cardId]?.attributes?.energy ?: 99 }, { it.cardName.lowercase() })
    return listOf(
        Zone("legend", "Legend", listOfNotNull(deck.legend)),
        Zone("champion", "Chosen champion", listOfNotNull(deck.champion)),
        Zone("fields", "Battlefields", deck.battlefields),
        Zone("main", "Main deck", deck.mainDeck.sortedWith(byEnergy)),
        Zone("side", "Sideboard", deck.sideDeck.sortedWith(byEnergy)),
        Zone("runes", "Runes", deck.runes),
    ).filter { it.entries.isNotEmpty() }
}

/** The ticked cards in the sheet's order, one entry per copy. */
private fun sources(zones: List<Zone>, picked: Set<String>, index: Map<String, Card>): List<ProxySource> =
    zones.flatMap { zone ->
        zone.entries.filter { key(zone, it) in picked }.flatMap { entry ->
            val card = index[entry.cardId]
            val url = card?.media?.imageUrl
            if (card == null || url == null) emptyList() else List(entry.count) { ProxySource(card.id, card.name, url) }
        }
    }
