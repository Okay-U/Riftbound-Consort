package pitopia.riftcount.decks

import kotlin.math.roundToInt
import pitopia.riftcount.cards.Card
import pitopia.riftcount.data.Decklist
import pitopia.riftcount.data.DecklistEntry

/**
 * Where the deck image (Okay's draft "Stapel", 2026-11-25; iOS DeckImageLayout.swift with the same numbers) puts
 * its piles: the main deck sorted by energy, the runes behind a divider right after it, the sideboard below, every
 * pile the same size. The piles shrink when the right column would run off the image. Plain JVM for
 * DeckImageLayoutTest. Sizes in pixels of the 1920 × 1080 image.
 */
class DeckImageLayout(main: List<Pile>, runes: List<Pile>, side: List<Pile>) {
    /** One card's copies: the card's id and how many. */
    data class Pile(val id: String, val count: Int)

    /** A pile, or the runes behind their divider: one item, so the divider never ends a row on its own. */
    sealed interface Item {
        data class One(val pile: Pile) : Item
        data class Runes(val piles: List<Pile>) : Item
    }

    data class Size(val width: Float, val height: Float)

    val pileWidth: Float
    val main: List<List<Item>>
    val side: List<List<Item>>

    init {
        val mainItems = main.map { Item.One(it) } + (if (runes.isEmpty()) emptyList() else listOf(Item.Runes(runes)))
        val sideItems = side.map { Item.One(it) }
        val width = WIDTHS.firstOrNull { height(mainItems, sideItems, it) <= COLUMN_HEIGHT } ?: WIDTHS.last()
        pileWidth = width
        this.main = rows(mainItems, width)
        this.side = rows(sideItems, width)
    }

    /** From the column's top to the lowest chip. */
    val height: Float get() = height(main.flatten(), side.flatten(), pileWidth)

    companion object {
        const val IMAGE_WIDTH = 1920
        const val IMAGE_HEIGHT = 1080

        /** The right column: its left edge, top, width, and height from its top to 52 above the bottom edge. */
        const val COLUMN_LEFT = 800f
        const val COLUMN_TOP = 62f
        const val COLUMN_WIDTH = 1060f
        const val COLUMN_HEIGHT = 966f
        const val GAP_X = 22f
        const val GAP_Y = 34f

        /** The runes' divider: the line and the space behind it. */
        const val DIVIDER = 23f

        /** Above the main deck: its label (18) and the space under it (40). */
        const val MAIN_HEAD = 58f

        /** Above the sideboard: space (44), the rule (1), space (20), the label (18) and the space under it (40). */
        const val SIDE_HEAD = 123f

        /** The count chip hangs this far below its pile. */
        const val CHIP_DROP = 10f

        /** Pile widths from the draft's down to the smallest that still reads. */
        val WIDTHS = listOf(100f, 92f, 84f, 76f, 68f, 60f, 52f)
        const val CARD_ASPECT = 1039f / 744f

        /** The deck's piles: main deck and sideboard by energy, then name, as the deck screen lists them. */
        fun of(deck: Decklist, index: Map<String, Card>): DeckImageLayout {
            val byEnergy = compareBy<DecklistEntry>({ index[it.cardId]?.attributes?.energy ?: 99 }, { it.cardName.lowercase() })
            fun piles(entries: List<DecklistEntry>) = entries.map { Pile(it.cardId, it.count) }
            return DeckImageLayout(piles(deck.mainDeck.sortedWith(byEnergy)), piles(deck.runes), piles(deck.sideDeck.sortedWith(byEnergy)))
        }

        fun cardHeight(width: Float) = (width * CARD_ASPECT).roundToInt().toFloat()

        /** How far each copy lies from the one behind it. */
        fun step(width: Float) = (width * 0.06f).roundToInt().toFloat()

        /** Three copies at most, so a pile of 7 runes stands as tall as a playset; its chip says 7. */
        fun layers(count: Int) = count.coerceIn(1, 3)

        fun size(pile: Pile, width: Float): Size {
            val extra = (layers(pile.count) - 1) * step(width)
            return Size(width + extra, cardHeight(width) + extra)
        }

        fun size(item: Item, width: Float): Size = when (item) {
            is Item.One -> size(item.pile, width)
            is Item.Runes -> {
                val sizes = item.piles.map { size(it, width) }
                Size(DIVIDER + sizes.sumOf { it.width.toDouble() }.toFloat() + GAP_X * maxOf(sizes.size - 1, 0), sizes.maxOfOrNull { it.height } ?: 0f)
            }
        }

        /** Rows that fill the column's width, as a wrapping flow does. */
        fun rows(items: List<Item>, width: Float): List<List<Item>> = items.fold(emptyList()) { rows, item ->
            val last = rows.lastOrNull()
            val used = last?.sumOf { (size(it, width).width + GAP_X).toDouble() }?.toFloat() ?: 0f
            if (last != null && used + size(item, width).width <= COLUMN_WIDTH) rows.dropLast(1) + listOf(last + item) else rows + listOf(listOf(item))
        }

        /** Each row as tall as its tallest pile, the gap between rows. */
        fun height(rows: List<List<Item>>, width: Float): Float =
            if (rows.isEmpty()) 0f else rows.sumOf { row -> (row.maxOfOrNull { size(it, width).height } ?: 0f).toDouble() }.toFloat() + GAP_Y * (rows.size - 1)

        private fun height(main: List<Item>, side: List<Item>, width: Float): Float {
            val sideBlock = if (side.isEmpty()) 0f else SIDE_HEAD + height(rows(side, width), width)
            return MAIN_HEAD + height(rows(main, width), width) + sideBlock + CHIP_DROP
        }
    }
}
