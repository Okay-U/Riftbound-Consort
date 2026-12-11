package pitopia.riftcount.decks

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.compose.ui.graphics.toArgb
import androidx.core.content.ContextCompat
import androidx.core.content.res.ResourcesCompat
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import pitopia.riftcount.R
import pitopia.riftcount.cards.Card
import pitopia.riftcount.cards.CardImages
import pitopia.riftcount.cards.CardStyle
import pitopia.riftcount.data.Decklist
import pitopia.riftcount.decks.DeckImageLayout.Companion.cardHeight
import pitopia.riftcount.decks.DeckImageLayout.Companion.size

/**
 * The deck as one picture to share (Okay's draft "Stapel", 2026-11-25; iOS DeckImage.swift with the same numbers),
 * 1920 × 1080: the legend's splash fades in from the left under the deck's name, the legend and the chosen
 * champion, the battlefields; on the right every card as a pile with its count, the runes after the main deck,
 * the sideboard below (piles in [DeckImageLayout]). The labels carry no counts and there is no footer (Okay).
 * Drawn with android.graphics, so it needs no window; every picture comes loaded (DeckImageMaker).
 */
class DeckImage(private val context: Context, private val deck: Decklist, private val index: Map<String, Card>, private val pictures: Map<String, Bitmap>, private val splash: Bitmap?) {
    private val display: Typeface = ResourcesCompat.getFont(context, R.font.big_shoulders_display) ?: Typeface.DEFAULT_BOLD
    private val caps: Typeface = ResourcesCompat.getFont(context, R.font.barlow_semibold) ?: Typeface.DEFAULT
    private val legend = deck.legend?.let { index[it.cardId] }
    private val champion = deck.champion?.let { index[it.cardId] }

    fun draw(): Bitmap {
        val bitmap = Bitmap.createBitmap(DeckImageLayout.IMAGE_WIDTH, DeckImageLayout.IMAGE_HEIGHT, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(BLACK)
        drawSplash(canvas)
        drawLeft(canvas)
        drawRight(canvas)
        return bitmap
    }

    // MARK: Left

    /** The splash fills the left square, 38 % in from its left, and fades out to the right and the bottom. */
    private fun drawSplash(canvas: Canvas) {
        val side = DeckImageLayout.IMAGE_HEIGHT.toFloat()
        canvas.save()
        canvas.clipRect(0f, 0f, side, side)
        val art = splash
        if (art != null) {
            val scale = max(side / art.width, side / art.height)
            val w = art.width * scale
            val h = art.height * scale
            val left = (side - w) * 0.38f
            val top = (side - h) * 0.3f
            canvas.drawBitmap(art, null, RectF(left, top, left + w, top + h), Paint(Paint.FILTER_BITMAP_FLAG).apply { alpha = (0.85f * 255).roundToInt() })
        } else {
            glow(canvas, side)
        }
        // The page is black, so black laid over the art is the same as the art fading out.
        val clear = 0x00000000
        canvas.drawRect(0f, 0f, side, side, Paint().apply { shader = LinearGradient(0f, 0f, side, 0f, intArrayOf(clear, clear, BLACK), floatArrayOf(0f, 0.3f, 0.92f), Shader.TileMode.CLAMP) })
        canvas.drawRect(0f, 0f, side, side, Paint().apply { shader = LinearGradient(0f, 0f, 0f, side, intArrayOf(clear, clear, BLACK), floatArrayOf(0f, 0.55f, 1f), Shader.TileMode.CLAMP) })
        canvas.restore()
    }

    /** No splash: the legend's glow (DeckArt's legendGlow), the first domain top left, the second bottom right. */
    private fun glow(canvas: Canvas, side: Float) {
        val domains = legend?.domains.orEmpty()
        val a = CardStyle.domainColor(domains.getOrNull(0)).toArgb()
        val b = CardStyle.domainColor(domains.getOrNull(1) ?: domains.getOrNull(0)).toArgb()
        val r = side * 1.1f
        canvas.drawColor(0xD9111111.toInt())
        canvas.drawRect(0f, 0f, side, side, Paint().apply {
            shader = RadialGradient(side * 0.2f, side * 0.1f, r, intArrayOf(alpha(a, 0.77f), alpha(a, 0.28f), 0), floatArrayOf(0f, 0.4f, 0.7f), Shader.TileMode.CLAMP)
        })
        canvas.drawRect(0f, 0f, side, side, Paint().apply {
            shader = RadialGradient(side * 0.9f, side, r, intArrayOf(alpha(b, 0.72f), alpha(b, 0.21f), 0), floatArrayOf(0f, 0.45f, 0.75f), Shader.TileMode.CLAMP)
        })
    }

    private fun drawLeft(canvas: Canvas) {
        val x = 64f
        val brand = displayPaint(20f, 800, GREEN).apply { letterSpacing = 0.32f }
        var y = 56f + drawTop(canvas, "RIFTCOUNT", x, 56f, brand)

        // The name in a box as tall as the draft's tight line, shrunk to the column's width when long.
        val nameTop = y + 26f
        val name = displayPaint(150f, 900, WHITE)
        val text = deck.name.uppercase()
        val wide = name.measureText(text)
        if (wide > COLUMN) name.textSize = 150f * max(0.3f, COLUMN / wide)
        val bounds = Rect().also { name.getTextBounds(text, 0, text.length, it) }
        canvas.drawText(text, x, nameTop + 65f - (bounds.top + bounds.bottom) / 2f, name)
        y = nameTop + 130f

        legend?.let { card ->
            y += 20f
            var cx = x
            card.domains.forEach { domain ->
                drawRune(canvas, domain, cx, y, 28f)
                cx += 38f
            }
            cx += 6f
            val line = capsPaint(20f, white(0.86f))
            val words = (listOf(card.title) + listOfNotNull(card.subtitle)).joinToString(" · ").uppercase()
            drawMiddle(canvas, fit(words, line, x + COLUMN - cx), cx, y + 14f, line)
            y += 28f
        }

        if (legend != null || champion != null) {
            y += 50f
            val w = HERO_WIDTH
            val h = cardHeight(w)
            legend?.let { drawCard(canvas, it, w, RectF(x, y + 10f, x + w, y + 10f + h), rotation = -6f) }
            champion?.let { card ->
                drawCard(canvas, card, w, RectF(x + CHAMPION_SHIFT, y, x + CHAMPION_SHIFT + w, y + h), rotation = 5f, ring = true)
                drawTop(canvas, "CHOSEN CHAMPION", x + CHAMPION_SHIFT + 30f, y + h + 40f, capsPaint(12f, GREEN))
            }
            y += h + 20f
        }

        y += 70f
        deck.battlefields.forEachIndexed { i, entry ->
            val card = index[entry.cardId]
            val fx = x + i * (FIELD_WIDTH + 16f)
            drawCard(canvas, card, FIELD_WIDTH, RectF(fx, y, fx + FIELD_WIDTH, y + FIELD_HEIGHT), name = card?.name ?: entry.cardName)
            val label = capsPaint(12f, white(0.7f))
            drawTop(canvas, fit((card?.name ?: entry.cardName).uppercase(), label, FIELD_WIDTH), fx, y + FIELD_HEIGHT + 8f, label)
        }
    }

    // MARK: Right

    private fun drawRight(canvas: Canvas) {
        val layout = DeckImageLayout.of(deck, index)
        val label = capsPaint(15f, white(0.62f))
        var y = DeckImageLayout.COLUMN_TOP
        drawMiddle(canvas, "MAIN DECK", DeckImageLayout.COLUMN_LEFT, y + 9f, label)
        y = drawRows(canvas, layout.main, layout.pileWidth, y + 58f)
        if (layout.side.isNotEmpty()) {
            y += 44f
            canvas.drawRect(DeckImageLayout.COLUMN_LEFT, y, DeckImageLayout.COLUMN_LEFT + DeckImageLayout.COLUMN_WIDTH, y + 1f, fill(white(0.12f)))
            y += 21f
            drawMiddle(canvas, "SIDEBOARD", DeckImageLayout.COLUMN_LEFT, y + 9f, label)
            drawRows(canvas, layout.side, layout.pileWidth, y + 58f)
        }
    }

    /** Rows from [top], each pile on its row's bottom line; returns the last row's bottom. */
    private fun drawRows(canvas: Canvas, rows: List<List<DeckImageLayout.Item>>, width: Float, top: Float): Float {
        var rowTop = top
        rows.forEach { row ->
            val rowHeight = row.maxOf { size(it, width).height }
            var x = DeckImageLayout.COLUMN_LEFT
            row.forEach { item ->
                val s = size(item, width)
                val bottom = rowTop + rowHeight
                when (item) {
                    is DeckImageLayout.Item.One -> drawPile(canvas, item.pile, x, bottom, width)
                    is DeckImageLayout.Item.Runes -> {
                        canvas.drawRect(x, bottom - s.height, x + 1f, bottom, fill(white(0.16f)))
                        var px = x + DeckImageLayout.DIVIDER
                        item.piles.forEach { pile ->
                            drawPile(canvas, pile, px, bottom, width)
                            px += size(pile, width).width + DeckImageLayout.GAP_X
                        }
                    }
                }
                x += s.width + DeckImageLayout.GAP_X
            }
            rowTop += rowHeight + DeckImageLayout.GAP_Y
        }
        return rowTop - DeckImageLayout.GAP_Y
    }

    /** The copies down and to the right of each other, the front one on top, the count on its corner. */
    private fun drawPile(canvas: Canvas, pile: DeckImageLayout.Pile, x: Float, bottom: Float, width: Float) {
        val card = index[pile.id]
        val s = size(pile, width)
        val top = bottom - s.height
        val step = DeckImageLayout.step(width)
        val h = cardHeight(width)
        repeat(DeckImageLayout.layers(pile.count)) { k ->
            drawCard(canvas, card, PILE_WIDTH, RectF(x + k * step, top + k * step, x + k * step + width, top + k * step + h))
        }
        drawChip(canvas, pile.count, x + s.width + 8f, bottom + DeckImageLayout.CHIP_DROP)
    }

    // MARK: Pieces

    /**
     * A card's picture with rounded corners and its shadow, or its name on a dark card without one. [loadWidth] is
     * the width its picture was loaded for (DeckImageMaker); [ring] is the chosen champion's green ring.
     */
    private fun drawCard(canvas: Canvas, card: Card?, loadWidth: Float, rect: RectF, rotation: Float = 0f, ring: Boolean = false, name: String? = null) {
        val radius = min(rect.width(), rect.height()) * 0.05f
        canvas.save()
        if (rotation != 0f) canvas.rotate(rotation, rect.centerX(), rect.centerY())
        if (ring) {
            val outer = RectF(rect.left - 3f, rect.top - 3f, rect.right + 3f, rect.bottom + 3f)
            canvas.drawRoundRect(outer, radius + 3f, radius + 3f, fill(GREEN).apply { setShadowLayer(28f, 0f, 14f, alpha(BLACK, 0.8f)) })
        } else {
            canvas.drawRoundRect(rect, radius, radius, fill(BLACK).apply { setShadowLayer(16f, 0f, 8f, alpha(BLACK, 0.7f)) })
        }
        val art = card?.let { url(it, loadWidth) }?.let { pictures[it] }
        canvas.clipPath(Path().apply { addRoundRect(rect, radius, radius, Path.Direction.CW) })
        if (art != null && rect.width() > rect.height() && art.height > art.width) {
            // A battlefield Riot stores upright (turned a quarter to the left) is turned back into its landscape frame.
            val turned = RectF(rect.centerX() - rect.height() / 2f, rect.centerY() - rect.width() / 2f, rect.centerX() + rect.height() / 2f, rect.centerY() + rect.width() / 2f)
            canvas.rotate(90f, rect.centerX(), rect.centerY())
            canvas.drawBitmap(art, crop(art, turned), turned, Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
        } else if (art != null) {
            canvas.drawBitmap(art, crop(art, rect), rect, Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
        } else {
            canvas.drawRect(rect, fill(0xFF1A1A1A.toInt()))
            val paint = TextPaint(capsPaint(max(rect.width() * 0.11f, 9f), white(0.7f), tracking = 0f))
            val layout = StaticLayout.Builder.obtain(name ?: card?.name.orEmpty(), 0, (name ?: card?.name.orEmpty()).length, paint, (rect.width() - 12f).toInt().coerceAtLeast(1))
                .setAlignment(Layout.Alignment.ALIGN_CENTER).build()
            canvas.translate(rect.left + 6f, rect.centerY() - layout.height / 2f)
            layout.draw(canvas)
        }
        canvas.restore()
    }

    /** The count on a pile's corner, its bottom right at ([right], [bottom]): the green chip of the scoreboard's numbers. */
    private fun drawChip(canvas: Canvas, count: Int, right: Float, bottom: Float) {
        val text = "$count"
        val paint = displayPaint(28f, 900, BLACK)
        val w = max(38f, paint.measureText(text) + 16f)
        val rect = RectF(right - w, bottom - 38f, right, bottom)
        canvas.drawRoundRect(rect, 19f, 19f, fill(GREEN).apply { setShadowLayer(16f, 0f, 0f, alpha(GREEN, 0.55f)) })
        val border = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = 3f; color = BLACK }
        canvas.drawRoundRect(RectF(rect.left + 1.5f, rect.top + 1.5f, rect.right - 1.5f, rect.bottom - 1.5f), 17.5f, 17.5f, border)
        val bounds = Rect().also { paint.getTextBounds(text, 0, text.length, it) }
        canvas.drawText(text, rect.centerX() - paint.measureText(text) / 2f, rect.centerY() - (bounds.top + bounds.bottom) / 2f, paint)
    }

    /** The app's rune: Riot's glyph in black on a disc of the domain's colour (the deck's rune list). */
    private fun drawRune(canvas: Canvas, domain: String, x: Float, y: Float, size: Float) {
        val color = CardStyle.domainColor(domain).toArgb()
        canvas.drawCircle(x + size / 2f, y + size / 2f, size / 2f, fill(color).apply { setShadowLayer(size * 0.4f, 0f, 0f, alpha(color, 0.53f)) })
        ContextCompat.getDrawable(context, CardStyle.glyph(domain))?.mutate()?.let { glyph ->
            glyph.setBounds((x + size / 4f).roundToInt(), (y + size / 4f).roundToInt(), (x + size * 3f / 4f).roundToInt(), (y + size * 3f / 4f).roundToInt())
            glyph.setTint(BLACK)
            glyph.draw(canvas)
        }
    }

    /** Text with its line's top at [top]; returns the line's height. */
    private fun drawTop(canvas: Canvas, text: String, x: Float, top: Float, paint: Paint): Float {
        val m = paint.fontMetrics
        canvas.drawText(text, x, top - m.ascent, paint)
        return m.descent - m.ascent
    }

    /** Text with its line centred on [middle]. */
    private fun drawMiddle(canvas: Canvas, text: String, x: Float, middle: Float, paint: Paint) {
        val m = paint.fontMetrics
        canvas.drawText(text, x, middle - (m.ascent + m.descent) / 2f, paint)
    }

    private fun fit(text: String, paint: Paint, width: Float) = TextUtils.ellipsize(text, TextPaint(paint), width, TextUtils.TruncateAt.END).toString()

    private fun displayPaint(size: Float, weight: Int, color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = display
        textSize = size
        this.color = color
        setFontVariationSettings("'wght' $weight")
    }

    private fun capsPaint(size: Float, color: Int, tracking: Float = 0.16f) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = caps
        textSize = size
        this.color = color
        letterSpacing = tracking
    }

    companion object {
        /** The widths the pictures are drawn at; they load at twice that. */
        const val PILE_WIDTH = 100f
        const val HERO_WIDTH = 230f
        const val FIELD_WIDTH = 178f
        const val FIELD_HEIGHT = 127f

        /** How far right of the legend the chosen champion lies: about three quarters of the legend shows (Okay). */
        private const val CHAMPION_SHIFT = 175f
        private const val COLUMN = 700f
        private const val BLACK = 0xFF000000.toInt()
        private const val WHITE = 0xFFFFFFFF.toInt()
        private const val GREEN = 0xFF2BE38B.toInt()

        fun url(card: Card, drawnWidth: Float): String? = card.media?.imageUrl?.let { CardImages.sized(it, (drawnWidth * 2).toInt()) }

        /** Every card picture the image draws, with the card's name; the splash loads on its own. */
        fun pictures(deck: Decklist, index: Map<String, Card>): List<Pair<String, String>> {
            fun at(ids: List<String>, width: Float) = ids.mapNotNull { id -> index[id]?.let { card -> url(card, width)?.let { card.name to it } } }
            return at(listOfNotNull(deck.legend?.cardId, deck.champion?.cardId), HERO_WIDTH) +
                at(deck.battlefields.map { it.cardId }, FIELD_WIDTH) +
                at((deck.mainDeck + deck.sideDeck + deck.runes).map { it.cardId }, PILE_WIDTH)
        }

        private fun white(a: Float) = alpha(WHITE, a)

        private fun alpha(color: Int, a: Float) = (color and 0x00FFFFFF) or ((a * 255).roundToInt() shl 24)

        private fun fill(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

        /** The middle of [art] with [rect]'s shape: the picture fills the card and the rest is cut off. */
        private fun crop(art: Bitmap, rect: RectF): Rect {
            val scale = max(rect.width() / art.width, rect.height() / art.height)
            val w = rect.width() / scale
            val h = rect.height() / scale
            val left = (art.width - w) / 2f
            val top = (art.height - h) / 2f
            return Rect(left.roundToInt(), top.roundToInt(), (left + w).roundToInt(), (top + h).roundToInt())
        }
    }
}
