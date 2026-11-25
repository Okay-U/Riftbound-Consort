package pitopia.riftcount.decks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pitopia.riftcount.decks.DeckImageLayout.Item
import pitopia.riftcount.decks.DeckImageLayout.Pile

/** The deck image's piles, the same cases and numbers as iOS tools/check-decks (DeckImageLayout). */
class DeckImageLayoutTest {
    private fun piles(counts: List<Int>, tag: String) = counts.mapIndexed { i, c -> Pile("$tag$i", c) }

    @Test
    fun `Okay's draft deck keeps the draft's size`() {
        val sand = DeckImageLayout(piles(listOf(2, 2, 3, 2, 1, 3, 2, 3, 3, 2, 2, 1, 3, 2, 2, 3, 3), "m"), piles(listOf(7, 5), "r"), piles(listOf(2, 1, 2, 1, 1, 1), "s"))
        assertEquals(100f, sand.pileWidth)
        assertEquals("rows of 8, then the last card with the runes", listOf(8, 8, 2), sand.main.map { it.size })
        assertEquals("the runes in one group after the main deck", Item.Runes(piles(listOf(7, 5), "r")), sand.main.last().last())
        assertEquals("the sideboard in one row", listOf(6), sand.side.map { it.size })
        assertEquals(861f, sand.height)
    }

    @Test
    fun `seven runes stand as tall as a playset`() {
        assertEquals(DeckImageLayout.size(Pile("x", 3), 100f).height, DeckImageLayout.size(Pile("r", 7), 100f).height)
    }

    @Test
    fun `39 singles shrink until they fit, every row in the column`() {
        val crowded = DeckImageLayout(piles(List(39) { 1 }, "m"), piles(listOf(6, 6), "r"), piles(List(8) { 1 }, "s"))
        assertEquals(76f, crowded.pileWidth)
        assertTrue(crowded.height <= DeckImageLayout.COLUMN_HEIGHT)
        for (row in crowded.main + crowded.side) {
            val used = row.sumOf { DeckImageLayout.size(it, crowded.pileWidth).width.toDouble() } + DeckImageLayout.GAP_X * (row.size - 1)
            assertTrue(used <= DeckImageLayout.COLUMN_WIDTH)
        }
    }

    @Test
    fun `an empty deck`() {
        val none = DeckImageLayout(emptyList(), emptyList(), emptyList())
        assertTrue(none.main.isEmpty() && none.side.isEmpty())
        assertEquals(100f, none.pileWidth)
    }
}
