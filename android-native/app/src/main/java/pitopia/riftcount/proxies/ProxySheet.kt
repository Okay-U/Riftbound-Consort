package pitopia.riftcount.proxies

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import pitopia.riftcount.cards.AddToDeckSheet
import pitopia.riftcount.cards.Card
import pitopia.riftcount.data.DecklistEntry
import pitopia.riftcount.data.DecklistStore
import pitopia.riftcount.decks.ArtBox
import pitopia.riftcount.decks.PileGallery
import pitopia.riftcount.decks.Segmented
import pitopia.riftcount.decks.SheetText
import pitopia.riftcount.decks.SmallButton
import pitopia.riftcount.decks.bottomShade
import pitopia.riftcount.decks.galleryGroups
import pitopia.riftcount.platform.Haptic
import pitopia.riftcount.platform.haptic
import pitopia.riftcount.ui.common.Sheet
import pitopia.riftcount.ui.common.ToastHost
import pitopia.riftcount.ui.common.Toaster
import pitopia.riftcount.ui.theme.RiftType

private val Caps = RiftType.Caption.copy(fontSize = 11.5.sp, letterSpacing = 0.12.em, color = Color.White.copy(alpha = 0.85f))

/**
 * The proxy list, opened from the Decks table next to the Shortlist (Okay 2026-11-24, iOS RiftProxySheet), laid
 * out like a deck: the newest card's art in the banner, the cards as a gallery or a list by type or energy. A tap
 * on a card opens its Add to deck sheet, whose Proxy list row sets the copies. Print at the foot.
 */
@Composable
fun ProxySheet(index: Map<String, Card>, decks: DecklistStore, onNewDeck: (Card) -> Unit, onDismiss: () -> Unit) {
    val toaster = remember { Toaster() }
    val view = LocalView.current
    var asList by remember { mutableStateOf(false) }
    var byEnergy by remember { mutableStateOf(false) }
    var open by remember { mutableStateOf<Card?>(null) }
    var confirm by remember { mutableStateOf(false) }
    val entries = ProxyList.entries
    val total = ProxyList.total
    val sheets = ProxyLayout(ProxyPaper.A4).pages(total)
    Sheet("Proxy list", onDismiss, overlay = { ToastHost(toaster) }, footer = {
        ProxyPrintBar(printOrder(entries, index), "Riftcount proxies", toaster::show)
    }) {
        val newest = entries.lastOrNull()?.let { index[it.cardId] }
        Box(Modifier.fillMaxWidth().height(170.dp).clip(RoundedCornerShape(18.dp))) {
            ArtBox(newest, LocalWindowInfo.current.containerSize.width, Modifier.fillMaxSize(), initial = "P") {
                Box(Modifier.fillMaxSize().bottomShade(0.3f))
            }
            Column(Modifier.align(Alignment.BottomStart).padding(16.dp)) {
                BasicText("Proxy list", style = RiftType.Title.copy(fontSize = 38.sp, lineHeight = 36.sp, color = Color.White))
                BasicText(
                    if (total == 0) "NOTHING TO PRINT YET" else "$total ${if (total == 1) "CARD" else "CARDS"} · $sheets ${if (sheets == 1) "SHEET" else "SHEETS"}",
                    Modifier.padding(top = 6.dp),
                    style = Caps,
                )
            }
        }
        if (entries.isEmpty()) {
            BasicText(
                "Put cards on it from their Add to deck sheet in Cards. Each prints as many copies as you set.",
                Modifier.padding(top = 14.dp),
                style = SheetText,
            )
        } else {
            Row(Modifier.fillMaxWidth().padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Segmented(listOf("Gallery", "List"), if (asList) 1 else 0, Modifier.weight(1f), height = 36.dp) { asList = it == 1 }
                Segmented(listOf("Type", "Energy"), if (byEnergy) 1 else 0, Modifier.weight(1f), height = 36.dp) { byEnergy = it == 1 }
            }
            PileGallery(entries, index, byEnergy, championId = null, list = asList, onTap = { open = it })
            SmallButton(if (confirm) "Tap again to clear the list" else "Clear the list", Modifier.padding(top = 14.dp)) {
                if (confirm) ProxyList.clear()
                confirm = !confirm
                view.haptic(Haptic.Warning)
            }
        }
    }
    open?.let { card ->
        AddToDeckSheet(card, decks, index, onNewDeck = { onNewDeck(card) }) { open = null }
    }
}

/** The list's cards in the gallery's order (by type), one entry per copy; a card without a picture is left out. */
private fun printOrder(entries: List<DecklistEntry>, index: Map<String, Card>): List<ProxySource> =
    galleryGroups(entries.mapNotNull { e -> index[e.cardId]?.let { it to e.count } }, byEnergy = false).flatMap { (_, group) ->
        group.flatMap { (card, count) -> card.media?.imageUrl?.let { url -> List(count) { ProxySource(card.id, card.name, url) } }.orEmpty() }
    }
