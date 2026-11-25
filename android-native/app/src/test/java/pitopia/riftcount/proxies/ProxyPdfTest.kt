package pitopia.riftcount.proxies

import java.util.Locale
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The proxy sheet's layout, frame reader and PDF, the checks of iOS tools/check-proxies (without the live sheet). */
class ProxyPdfTest {
    private fun near(a: Double, b: Double) = abs(a - b) < 0.001

    private fun bytes(vararg v: Int) = ByteArray(v.size) { v[it].toByte() }

    /** A JPEG's first bytes up to its frame header: all the writer reads of it. */
    private fun jpeg(width: Int, height: Int) =
        bytes(0xFF, 0xD8, 0xFF, 0xC0, 0x00, 0x11, 0x08, height shr 8, height and 0xFF, width shr 8, width and 0xFF, 0x03)

    @Test
    fun `A4 and Letter hold three by three, centred`() {
        val a4 = ProxyLayout(ProxyPaper.A4)
        val letter = ProxyLayout(ProxyPaper.Letter)
        assertEquals(listOf(3, 3, 9), listOf(a4.columns, a4.rows, a4.perPage))
        assertEquals(listOf(3, 3), listOf(letter.columns, letter.rows))
        assertTrue(near(a4.left, 8.5) && near(a4.top, 14.5) && near(a4.right, 201.5) && near(a4.bottom, 282.5))
        assertTrue("5 mm or more to the edge", near(letter.left, 11.45) && near(letter.top, 5.7))
    }

    @Test
    fun `2 mm of white between neighbours, slots over pages`() {
        val a4 = ProxyLayout(ProxyPaper.A4)
        assertTrue(near(a4.slot(1).first - a4.slot(0).first - ProxyLayout.CARD_WIDTH, 2.0))
        assertTrue(near(a4.slot(3).second - a4.slot(0).second - ProxyLayout.CARD_HEIGHT, 2.0))
        assertTrue("card 11 is the second on page 2", near(a4.slot(10).first, 8.5 + 65) && near(a4.slot(10).second, 14.5))
        assertTrue("card 9 sits bottom right", near(a4.slot(8).first, 8.5 + 130) && near(a4.slot(8).second, 14.5 + 180))
        assertEquals(listOf(1, 1, 2), listOf(0, 9, 10).map(a4::pages))
    }

    @Test
    fun `cut marks at both ends of every cut, only in the margin`() {
        for (paper in ProxyPaper.entries) {
            val l = ProxyLayout(paper)
            val ends = l.cutMarks.flatMap { listOf(it.x1 to it.y1, it.x2 to it.y2) }
            assertEquals(24, l.cutMarks.size)
            assertTrue("${paper.label}: on the paper", ends.all { (x, y) -> x in 0.0..paper.widthMm && y in 0.0..paper.heightMm })
            assertTrue("${paper.label}: none on a card", ends.none { (x, y) -> x > l.left && x < l.right && y > l.top && y < l.bottom })
        }
    }

    @Test
    fun `Letter in North America, A4 elsewhere`() {
        assertEquals(ProxyPaper.Letter, ProxyPaper.standard("US"))
        assertEquals(ProxyPaper.Letter, ProxyPaper.standard("ca"))
        assertEquals(ProxyPaper.A4, ProxyPaper.standard("DE"))
        assertEquals(ProxyPaper.A4, ProxyPaper.standard(null))
        assertEquals(ProxyPaper.Letter, ProxyPaper.of("letter"))
    }

    @Test
    fun `JPEG frames`() {
        val progressive = bytes(0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, 0xFF, 0xC2, 0x00, 0x11, 0x08, 0x04, 0x0F, 0x02, 0xE8, 0x03, 0x01, 0x22, 0x00)
        assertEquals(ProxyPicture.Frame(744, 1039, 3), ProxyPicture.frame(progressive))
        assertNull("a PNG is no JPEG", ProxyPicture.frame(bytes(0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A)))
        assertNull("a scan before any frame", ProxyPicture.frame(bytes(0xFF, 0xD8, 0xFF, 0xDA, 0x00, 0x02)))
    }

    @Test
    fun `print URL keeps Riot's tag and replaces the size`() {
        assertEquals(
            "https://cmsassets.rgpub.io/sanity/x-744x1039.png?accountingTag=RB&w=1040&h=1040&fit=max&fm=jpg&q=90",
            ProxyPictures.printUrl("https://cmsassets.rgpub.io/sanity/x-744x1039.png?accountingTag=RB&w=300"),
        )
        assertEquals("https://example.com/a.png?w=3", ProxyPictures.printUrl("https://example.com/a.png?w=3"))
    }

    @Test
    fun `eleven cards on two pages, each picture stored once`() {
        val units = (0 until 8).map { requireNotNull(ProxyPicture.of("c$it", jpeg(744, 1039))) }
        val field = requireNotNull(ProxyPicture.of("bf", jpeg(1039, 744)))
        val cards = units + field + units[0] + units[0]
        for (paper in ProxyPaper.entries) {
            val pdf = ProxyPdf.make(cards, paper, "Riftcount proxies (test)")
            val text = String(pdf, Charsets.ISO_8859_1)
            assertEquals(9, text.split("/Subtype /Image").size - 1)
            assertEquals(2, text.split("/Type /Page /Parent").size - 1)
            val box = "/MediaBox [0 0 %.3f %.3f]".format(Locale.ROOT, paper.widthMm * 72 / 25.4, paper.heightMm * 72 / 25.4)
            assertTrue("${paper.label}: page size", text.contains(box))
            assertTrue("${paper.label}: the battlefield turned upright", text.contains("q 0 249.449 -178.583 0 "))
            assertTrue("${paper.label}: cross-reference table", crossReferenceHolds(text))
        }
    }

    /** True when every object the table lists starts where the table says (bytes read as ISO-8859-1: one char a byte). */
    private fun crossReferenceHolds(pdf: String): Boolean {
        val table = pdf.substring(pdf.lastIndexOf("startxref\n") + 10).lineSequence().first().toInt()
        val lines = pdf.substring(table).split("\n")
        if (lines[0] != "xref") return false
        val count = lines[1].split(" ").last().toInt()
        return (1 until count).all { n -> pdf.startsWith("$n 0 obj\n", lines[2 + n].take(10).toInt()) }
    }
}
