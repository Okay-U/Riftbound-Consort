package pitopia.riftcount.proxies

import java.io.ByteArrayOutputStream
import java.util.Locale

/*
 * Proxy sheets as a PDF (Okay 2026-11-24, format after piltoverarchive.com/proxies), the file iOS writes too
 * (Redesign/Proxies/ProxyPDF.swift): cards at 63 × 88 mm, three by three on A4 or US Letter with 2 mm of white
 * between them, the grid centred, grey cut marks in the margin at every card edge and nothing printed on the
 * cards. Riot's JPEGs go in unchanged; PdfDocument would store every picture losslessly, about 1.5 MB a card.
 * A landscape picture (the battlefields) is turned a quarter to the left, as on the printed card. Plain JVM,
 * so ProxyPdfTest runs it.
 */

/** The sheet's paper, portrait; [key] is the saved choice, the same as iOS. */
enum class ProxyPaper(val key: String, val label: String, val widthMm: Double, val heightMm: Double) {
    A4("a4", "A4", 210.0, 297.0),
    Letter("letter", "Letter", 215.9, 279.4);

    companion object {
        /** Regions that print on US Letter (CLDR's paper size data); A4 everywhere else. */
        private val letterRegions = setOf("BZ", "CA", "CL", "CO", "CR", "GT", "MX", "NI", "PA", "PH", "PR", "SV", "US", "VE")

        fun standard(region: String?): ProxyPaper = if (region?.uppercase(Locale.ROOT)?.let { it in letterRegions } == true) Letter else A4

        fun of(key: String): ProxyPaper? = entries.firstOrNull { it.key == key }
    }
}

/** Where the cards and the cut marks go, in millimetres from the page's top left. */
class ProxyLayout(val paper: ProxyPaper) {
    data class Line(val x1: Double, val y1: Double, val x2: Double, val y2: Double)

    val columns = maxOf(1, ((paper.widthMm - 2 * MIN_MARGIN + GAP) / (CARD_WIDTH + GAP)).toInt())
    val rows = maxOf(1, ((paper.heightMm - 2 * MIN_MARGIN + GAP) / (CARD_HEIGHT + GAP)).toInt())

    /** The grid's top left corner. */
    val left = (paper.widthMm - columns * (CARD_WIDTH + GAP) + GAP) / 2
    val top = (paper.heightMm - rows * (CARD_HEIGHT + GAP) + GAP) / 2

    val perPage get() = columns * rows
    val right get() = left + columns * (CARD_WIDTH + GAP) - GAP
    val bottom get() = top + rows * (CARD_HEIGHT + GAP) - GAP

    fun pages(count: Int) = maxOf(1, (count + perPage - 1) / perPage)

    /** Top left corner (x, y) of the card at [index] (counted over all pages) on its page. */
    fun slot(index: Int): Pair<Double, Double> {
        val onPage = index % perPage
        return (left + (onPage % columns) * (CARD_WIDTH + GAP)) to (top + (onPage / columns) * (CARD_HEIGHT + GAP))
    }

    /** Every card edge continued into the margin on both sides; the cards line up, so each pair of marks is one straight cut. */
    val cutMarks: List<Line>
        get() {
            val across = (left - MARK_GAP).coerceIn(0.0, MARK_LENGTH)
            val down = (top - MARK_GAP).coerceIn(0.0, MARK_LENGTH)
            val edgesX = (0 until columns).flatMap { c -> (left + c * (CARD_WIDTH + GAP)).let { listOf(it, it + CARD_WIDTH) } }
            val edgesY = (0 until rows).flatMap { r -> (top + r * (CARD_HEIGHT + GAP)).let { listOf(it, it + CARD_HEIGHT) } }
            val vertical = edgesX.flatMap { x ->
                listOf(Line(x, top - MARK_GAP - down, x, top - MARK_GAP), Line(x, bottom + MARK_GAP, x, bottom + MARK_GAP + down))
            }
            val horizontal = edgesY.flatMap { y ->
                listOf(Line(left - MARK_GAP - across, y, left - MARK_GAP, y), Line(right + MARK_GAP, y, right + MARK_GAP + across, y))
            }
            return vertical + horizontal
        }

    companion object {
        const val CARD_WIDTH = 63.0
        const val CARD_HEIGHT = 88.0

        /** White between neighbouring cards (Okay 2026-11-24); more than 2.7 mm costs Letter its third row. */
        const val GAP = 2.0

        /** The least room between the grid and the paper's edge. */
        const val MIN_MARGIN = 5.0

        /** Cut marks start this far from the grid and run up to 5 mm into the margin. */
        const val MARK_GAP = 1.0
        const val MARK_LENGTH = 5.0
    }
}

/** One card's picture as JPEG bytes that go into the PDF unchanged. */
class ProxyPicture private constructor(val id: String, val jpeg: ByteArray, val width: Int, val height: Int, val components: Int) {
    val landscape get() = width > height

    data class Frame(val width: Int, val height: Int, val components: Int)

    companion object {
        private val FRAMES = setOf(0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF)

        /** Null when [jpeg] is no JPEG with a readable frame header in grey (1) or RGB (3): the PDF takes no others as they are. */
        fun of(id: String, jpeg: ByteArray): ProxyPicture? {
            val f = frame(jpeg)?.takeIf { it.components == 1 || it.components == 3 } ?: return null
            return ProxyPicture(id, jpeg, f.width, f.height, f.components)
        }

        /** Size and colour components from the first start-of-frame segment. */
        fun frame(data: ByteArray): Frame? {
            fun b(i: Int) = data[i].toInt() and 0xFF
            if (data.size <= 4 || b(0) != 0xFF || b(1) != 0xD8) return null
            var i = 2
            while (i + 3 < data.size) {
                if (b(i) != 0xFF) return null
                val marker = b(i + 1)
                when {
                    marker == 0xFF -> { i += 1; continue } // fill byte
                    marker == 0x01 || marker in 0xD0..0xD8 -> { i += 2; continue } // markers without a length
                    marker == 0xD9 || marker == 0xDA -> return null // the image or its scan before any frame
                    marker in FRAMES -> {
                        if (i + 9 >= data.size) return null
                        val height = b(i + 5) shl 8 or b(i + 6)
                        val width = b(i + 7) shl 8 or b(i + 8)
                        return if (width > 0 && height > 0) Frame(width, height, b(i + 9)) else null
                    }
                }
                val length = b(i + 2) shl 8 or b(i + 3)
                if (length < 2) return null
                i += 2 + length
            }
            return null
        }
    }
}

object ProxyPdf {
    private const val POINTS_PER_MM = 72 / 25.4

    /** Piltover Archive's cut guide: 0.2 mm in #9ca3af. */
    private const val MARK_WIDTH = 0.2
    private const val MARK_COLOUR = "0.612 0.639 0.686"

    /** A PDF of [cards] in order, three by three per page; a picture used more than once is stored once. */
    fun make(cards: List<ProxyPicture>, paper: ProxyPaper, title: String): ByteArray {
        val layout = ProxyLayout(paper)
        val pageCount = layout.pages(cards.size)
        val firstUse = LinkedHashMap<String, Int>()
        cards.forEach { if (it.id !in firstUse) firstUse[it.id] = firstUse.size }
        val pictures = firstUse.keys.map { id -> cards.first { it.id == id } }
        // Objects: 1 catalog, 2 page tree, 3 info, then the pictures, then a page and its content per page.
        val firstPicture = 4
        val firstPage = firstPicture + pictures.size
        val out = PdfOut()
        out.raw("%PDF-1.4\n%")
        out.bytes(byteArrayOf(0xE2.toByte(), 0xE3.toByte(), 0xCF.toByte(), 0xD3.toByte(), 0x0A))
        out.obj(1, "<< /Type /Catalog /Pages 2 0 R >>")
        val kids = (0 until pageCount).joinToString(" ") { "${firstPage + 2 * it} 0 R" }
        out.obj(2, "<< /Type /Pages /Kids [$kids] /Count $pageCount >>")
        out.obj(3, "<< /Title ${text(title)} /Creator ${text("Riftcount")} >>")
        pictures.forEachIndexed { k, p ->
            val colours = if (p.components == 1) "/DeviceGray" else "/DeviceRGB"
            out.stream(
                firstPicture + k,
                "/Type /XObject /Subtype /Image /Width ${p.width} /Height ${p.height} /ColorSpace $colours /BitsPerComponent 8 /Filter /DCTDecode",
                p.jpeg,
            )
        }
        for (page in 0 until pageCount) {
            val onPage = cards.withIndex().drop(page * layout.perPage).take(layout.perPage)
            val names = onPage.mapNotNull { firstUse[it.value.id] }.toSortedSet().joinToString(" ") { "/I$it ${firstPicture + it} 0 R" }
            out.obj(
                firstPage + 2 * page,
                "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${n(paper.widthMm * POINTS_PER_MM)} ${n(paper.heightMm * POINTS_PER_MM)}] " +
                    "/Resources << /XObject << $names >> >> /Contents ${firstPage + 2 * page + 1} 0 R >>",
            )
            val content = onPage.map { place(it.value, layout.slot(it.index), firstUse[it.value.id] ?: 0, paper.heightMm) } + marks(layout, paper.heightMm)
            out.stream(firstPage + 2 * page + 1, "", content.joinToString("\n").toByteArray(Charsets.UTF_8))
        }
        return out.finish(firstPage + 2 * pageCount - 1)
    }

    /** Draws a picture into the card's slot; a landscape one turned a quarter to the left fills it upright. */
    private fun place(card: ProxyPicture, slot: Pair<Double, Double>, picture: Int, pageHeight: Double): String {
        val w = ProxyLayout.CARD_WIDTH * POINTS_PER_MM
        val h = ProxyLayout.CARD_HEIGHT * POINTS_PER_MM
        val x = slot.first * POINTS_PER_MM
        val y = (pageHeight - slot.second - ProxyLayout.CARD_HEIGHT) * POINTS_PER_MM
        val matrix = if (card.landscape) "0 ${n(h)} ${n(-w)} 0 ${n(x + w)} ${n(y)}" else "${n(w)} 0 0 ${n(h)} ${n(x)} ${n(y)}"
        return "q $matrix cm /I$picture Do Q"
    }

    private fun marks(layout: ProxyLayout, pageHeight: Double): String {
        val lines = layout.cutMarks.map { l ->
            "${n(l.x1 * POINTS_PER_MM)} ${n((pageHeight - l.y1) * POINTS_PER_MM)} m ${n(l.x2 * POINTS_PER_MM)} ${n((pageHeight - l.y2) * POINTS_PER_MM)} l S"
        }
        return (listOf("q ${n(MARK_WIDTH * POINTS_PER_MM)} w $MARK_COLOUR RG") + lines + "Q").joinToString("\n")
    }

    /** A number with three decimals and a point whatever the locale. */
    private fun n(value: Double) = String.format(Locale.ROOT, "%.3f", value)

    /** A text string as UTF-16 with its byte order mark, so any title survives. */
    private fun text(s: String) = "<FEFF" + s.map { String.format(Locale.ROOT, "%04X", it.code) }.joinToString("") + ">"
}

/** The file being written: objects in order, each one's byte offset kept for the cross-reference table. */
private class PdfOut {
    private val data = ByteArrayOutputStream()
    private val offsets = HashMap<Int, Int>()

    fun raw(s: String) = bytes(s.toByteArray(Charsets.UTF_8))

    fun bytes(b: ByteArray) = data.write(b, 0, b.size)

    fun obj(number: Int, body: String) {
        offsets[number] = data.size()
        raw("$number 0 obj\n$body\nendobj\n")
    }

    fun stream(number: Int, dictionary: String, content: ByteArray) {
        offsets[number] = data.size()
        raw("$number 0 obj\n<< $dictionary${if (dictionary.isEmpty()) "" else " "}/Length ${content.size} >>\nstream\n")
        bytes(content)
        raw("\nendstream\nendobj\n")
    }

    /** The cross-reference table and the trailer for objects 1 through [objects]. */
    fun finish(objects: Int): ByteArray {
        val table = data.size()
        val entries = (1..objects).joinToString("") { String.format(Locale.ROOT, "%010d 00000 n \n", offsets[it] ?: 0) }
        raw("xref\n0 ${objects + 1}\n0000000000 65535 f \n$entries")
        raw("trailer\n<< /Size ${objects + 1} /Root 1 0 R /Info 3 0 R >>\nstartxref\n$table\n%%EOF\n")
        return data.toByteArray()
    }
}
