package pitopia.riftcount.score

import android.os.SystemClock
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.EnterExitState
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationVector1D
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateDp
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.graphics.Shadow as TextShadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import pitopia.riftcount.ui.common.Pill
import pitopia.riftcount.ui.common.Pressable
import pitopia.riftcount.ui.theme.RiftColors
import pitopia.riftcount.ui.theme.RiftEase
import pitopia.riftcount.ui.theme.RiftType

private val Standard = CubicBezierEasing(0.4f, 0f, 0.2f, 1f)
/** The cue's ripple (mock "C · Ripple"): out fast, settling soft. */
private val Give = CubicBezierEasing(0.2f, 0.7f, 0.2f, 1f)
private val Caps = TextStyle(fontFamily = RiftType.Text, fontWeight = FontWeight.SemiBold, fontSize = 11.sp, letterSpacing = 0.14.em)

@Composable
fun TopLine(
    legend: String,
    accent: Color,
    ink: Color,
    starter: Boolean,
    xp: Int,
    onXp: (Int) -> Unit,
    shown: Boolean = true,
    onName: (() -> Unit)? = null,
) {
    // Fades out once the game is decided, like the mock's `.ended .topline`.
    val alpha by animateFloatAsState(if (shown) 1f else 0f, tween(500), label = "topline")
    Row(Modifier.fillMaxWidth().graphicsLayer { this.alpha = alpha }, horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f, fill = false), verticalAlignment = Alignment.CenterVertically) {
            val name = @Composable { BasicText(legend.uppercase(), style = Caps.copy(color = Color.White.copy(alpha = 0.78f)), maxLines = 1) }
            // The name opens the game setup (deck, opponent), like iOS's deck pill.
            if (onName != null) Pressable(onName, Modifier.padding(vertical = 6.dp), label = "Change $legend", pressedScale = 0.96f) { name() } else name()
            if (starter) {
                Spacer(Modifier.width(8.dp))
                BasicText(
                    "GOES FIRST",
                    Modifier.background(accent, RoundedCornerShape(10.dp)).padding(horizontal = 8.dp, vertical = 3.dp),
                    style = Caps.copy(fontWeight = FontWeight.Bold, fontSize = 9.5.sp, letterSpacing = 0.1.em, color = ink),
                )
            }
        }
        XpPill(xp, shown, accent, ink, onXp)
    }
}

private val XpGold = Color(0xFFFFD15C)
private val XpHeight = 38.dp
private val XpDivider = Color.White.copy(alpha = 0.14f)

/**
 * XP as one outlined pill: spend, the count, gain (Okay, 2026-11-10: round buttons beside a stacked count sat off its
 * middle).
 */
@Composable
private fun XpPill(xp: Int, enabled: Boolean, accent: Color, ink: Color, onXp: (Int) -> Unit) {
    val shape = RoundedCornerShape(50)
    // A tap on either end swells the whole pill, like the action pills (Okay, 2026-11-10).
    val swell = remember { Animatable(1f) }
    val scope = rememberCoroutineScope()
    val step = { delta: Int -> scope.launch { swell.tapSwell() }; onXp(delta) }
    Row(
        Modifier.graphicsLayer { scaleX = swell.value; scaleY = swell.value }
            .height(XpHeight).background(Color.Black.copy(alpha = 0.35f), shape).border(1.dp, Color.White.copy(alpha = 0.24f), shape),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        XpStep("−", "Spend one XP", start = true, enabled, accent, ink) { step(-1) }
        XpCount(xp)
        XpStep("+", "Gain one XP", start = false, enabled, accent, ink) { step(1) }
    }
}

/** The pill's middle: XP in the display face, gold and glowing once there is any, with hairlines to the ends. */
@Composable
private fun XpCount(xp: Int) {
    val on = xp > 0
    val color by animateColorAsState(if (on) XpGold else Color.White, tween(300), label = "xp")
    val glow = if (on) with(LocalDensity.current) { TextShadow(XpGold.copy(alpha = 0.75f), Offset.Zero, 12.dp.toPx()) } else null
    Box(
        Modifier.fillMaxHeight().widthIn(min = 50.dp)
            .drawBehind {
                val h = 16.dp.toPx()
                val w = 1.dp.toPx()
                val y = (size.height - h) / 2
                drawRect(XpDivider, Offset(0f, y), Size(w, h))
                drawRect(XpDivider, Offset(size.width - w, y), Size(w, h))
            }
            .padding(horizontal = 8.dp)
            .clearAndSetSemantics { contentDescription = "$xp XP" },
        contentAlignment = Alignment.Center,
    ) {
        Row {
            BasicText(
                "$xp", Modifier.alignByBaseline(),
                style = TextStyle(fontFamily = RiftType.Display, fontWeight = FontWeight.Black, fontSize = 30.sp, fontFeatureSettings = "tnum", color = color, shadow = glow),
            )
            Spacer(Modifier.width(3.dp))
            BasicText(
                "XP", Modifier.alignByBaseline(),
                style = Caps.copy(fontWeight = FontWeight.Bold, fontSize = 11.sp, letterSpacing = 0.16.em, color = if (on) XpGold.copy(alpha = 0.9f) else Color.White.copy(alpha = 0.7f)),
            )
        }
    }
}

/**
 * One end of the XP pill: it lights in the half's colour while pressed and keeps its size, so the light fills its end;
 * the pill swells, not the end.
 */
@Composable
private fun XpStep(text: String, label: String, start: Boolean, enabled: Boolean, accent: Color, ink: Color, onClick: () -> Unit) {
    // Round on the pill's outer side only.
    val r = XpHeight / 2
    val shape = if (start) RoundedCornerShape(topStart = r, bottomStart = r) else RoundedCornerShape(topEnd = r, bottomEnd = r)
    LitPress(onClick, Modifier.size(34.dp, XpHeight), label, enabled, pressedScale = 1f, swells = false) { lit ->
        Box(Modifier.matchParentSize().background(accent.copy(alpha = 0.9f * lit), shape))
        BasicText(text, style = RiftType.Body.copy(fontWeight = FontWeight.SemiBold, fontSize = 18.sp, color = lerp(Color.White, ink, lit)))
    }
}

/**
 * The big number: the old value blurs up and away, the new one rises in, a drop of colour spreads. From 8 it glows in its
 * seat's colour (no stop there, 2v2 plays to 11).
 */
@Composable
fun ScoreNumber(
    value: Int, accent: Color, won: Boolean, label: String, modifier: Modifier = Modifier, sizeDp: Float = 188f,
    shadowed: Boolean = false,
) {
    val density = LocalDensity.current
    val numberSize = with(density) { sizeDp.dp.toSp() }
    // Below 8 over Legend art ([shadowed]): the mock's soft shadow, so the number stands off the picture.
    val shadow = with(density) {
        when {
            value >= TARGET -> TextShadow(accent.copy(alpha = 0.8f), Offset.Zero, 24.dp.toPx())
            shadowed -> TextShadow(Color.Black.copy(alpha = 0.6f), Offset(0f, 6.dp.toPx()), 34.dp.toPx())
            else -> null
        }
    }
    val style = TextStyle(
        fontFamily = RiftType.Display, fontWeight = FontWeight.Black, fontSize = numberSize, lineHeight = numberSize,
        fontFeatureSettings = "tnum", color = Color.White, textAlign = TextAlign.Center, shadow = shadow,
    )
    val lift by animateFloatAsState(if (won) 1f else 0f, tween(1100, easing = RiftEase), label = "won")
    Box(
        modifier
            .size((sizeDp * 1.38f).dp, (sizeDp * 1.04f).dp)
            .graphicsLayer { translationY = 60.dp.toPx() * lift; scaleX = 1f - 0.32f * lift; scaleY = 1f - 0.32f * lift }
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Drop(value, accent, (sizeDp * 0.8f))
        AnimatedContent(
            targetState = value,
            transitionSpec = {
                (fadeIn(tween(950, easing = RiftEase)) + slideInVertically(tween(950, easing = RiftEase)) { (it * 0.24f).toInt() } +
                    scaleIn(tween(950, easing = RiftEase), initialScale = 1.05f))
                    .togetherWith(
                        fadeOut(tween(650, easing = Standard)) + slideOutVertically(tween(650, easing = Standard)) { -(it * 0.26f).toInt() } +
                            scaleOut(tween(650, easing = Standard), targetScale = 0.92f),
                    )
                    // Not clipped to the number's box: the blur and the slide reach past it.
                    .using(SizeTransform(clip = false))
            },
            contentAlignment = Alignment.Center,
            label = "score",
        ) { v ->
            val blur by transition.animateDp(transitionSpec = { tween(if (targetState == EnterExitState.Visible) 950 else 650) }, label = "blur") {
                when (it) {
                    EnterExitState.PreEnter -> 16.dp
                    EnterExitState.Visible -> 0.dp
                    EnterExitState.PostExit -> 14.dp
                }
            }
            // The blur only draws inside its own layer: room around the digits, or it ends in a box.
            BasicText(v.toString(), Modifier.wrapContentSize(unbounded = true).blur(blur, BlurredEdgeTreatment.Unbounded).padding(32.dp), style = style)
        }
    }
}

/**
 * Your half's game actions beside the score, plain words that each ask first: Won and Lost end the game, Reset zeroes it
 * (Okay, 2026-11-10: no stop at 8, 2v2 plays to 11). Won shows in Riftcount's green from 8, whatever the seat's colour;
 * over Legend art ([art]) the words get a dark shade to stay readable. Each word's target is a row as wide as the widest
 * word and 48dp tall where three fit in [room], running on to the screen's edge; a tap between the words does nothing
 * (Okay, 2026-11-11: Won was easy to miss and to hit by mistake).
 */
@Composable
fun GameActions(lit: Boolean, art: Boolean, room: Dp, onWon: () -> Unit, onLost: () -> Unit, onReset: () -> Unit, modifier: Modifier = Modifier) {
    val shade = if (art) with(LocalDensity.current) { TextShadow(Color.Black.copy(alpha = 0.85f), Offset(0f, 1.dp.toPx()), 8.dp.toPx()) } else null
    val won by animateColorAsState(if (lit) RiftColors.You else Color.White.copy(alpha = 0.85f), tween(300), label = "won")
    val row = ((room - GameGap * 2) / 3).coerceIn(32.dp, 48.dp)
    Column(
        modifier
            .offset(x = GameMargin)
            .width(IntrinsicSize.Max)
            // The gaps take their taps, so these reach neither a word nor the number.
            .pointerInput(Unit) { detectTapGestures {} },
        horizontalAlignment = Alignment.End,
    ) {
        GameWord("WON", "I won", won, if (lit) FontWeight.Bold else FontWeight.SemiBold, shade, row, onWon)
        GameRule()
        GameWord("LOST", "I lost", Color.White.copy(alpha = 0.85f), FontWeight.SemiBold, shade, row, onLost)
        GameRule()
        GameWord("RESET", "Reset score", RiftColors.Danger, FontWeight.SemiBold, shade, row, onReset)
    }
}

private val GameGap = 10.dp
/** `Half`'s side margin: the targets run on through it. */
private val GameMargin = 20.dp

@Composable
private fun GameWord(text: String, label: String, color: Color, weight: FontWeight, shade: TextShadow?, height: Dp, onClick: () -> Unit) {
    Pressable(onClick, Modifier.fillMaxWidth().height(height), pressedScale = 0.96f, label = label, contentAlignment = Alignment.CenterEnd) {
        BasicText(text, Modifier.padding(start = 12.dp, end = GameMargin), style = Caps.copy(fontSize = 13.sp, fontWeight = weight, color = color, shadow = shade))
    }
}

@Composable
private fun GameRule() {
    Box(Modifier.height(GameGap).padding(end = GameMargin), contentAlignment = Alignment.Center) {
        Box(Modifier.width(26.dp).height(1.dp).background(Color.White.copy(alpha = 0.3f)))
    }
}

@Composable
private fun Drop(value: Int, accent: Color, sizeDp: Float) {
    val t = remember { Animatable(1f) }
    val first = remember { booleanArrayOf(true) }
    LaunchedEffect(value) {
        if (first[0]) { first[0] = false; return@LaunchedEffect }
        t.snapTo(0f)
        t.animateTo(1f, tween(1200, easing = RiftEase))
    }
    Box(
        Modifier
            .size(sizeDp.dp)
            .graphicsLayer { val p = t.value; scaleX = 0.3f + 2.3f * p; scaleY = 0.3f + 2.3f * p; alpha = 0.4f * (1f - p) }
            .background(accent, CircleShape),
    )
}

/** [cue] is bumped by a tap on the score: a ring runs out from all +1 pills at once (Okay, 2026-10-27). [art]: over Legend art. */
@Composable
fun ActionRow(accent: Color, ink: Color, onConquer: () -> Unit, onHold: () -> Unit, onEffect: () -> Unit, onFix: () -> Unit, height: Float = 54f, cue: Int = 0, art: Boolean = false) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        ActionButton("Conquer", "+1", "Conquer, plus one point", Modifier.weight(1f), height, true, accent, ink, onConquer, cue, cued = true, art = art)
        ActionButton("Hold", "+1", "Hold, plus one point", Modifier.weight(1f), height, false, accent, ink, onHold, cue, cued = true, art = art)
        ActionButton("Effect", "+1", "Card effect, plus one point", Modifier.weight(1f), height, false, accent, ink, onEffect, cue, cued = true, art = art)
        ActionButton("Fix", "−1", "Correct, minus one point", Modifier.weight(1f), height, false, accent, ink, onFix, art = art)
    }
}

/** Four players: the same four actions as a 2×2 grid, so the labels fit a quarter of the table. */
@Composable
fun ActionGrid(accent: Color, ink: Color, onConquer: () -> Unit, onHold: () -> Unit, onEffect: () -> Unit, onFix: () -> Unit, cue: Int = 0) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            ActionButton("Conquer", "+1", "Conquer, plus one point", Modifier.weight(1f), 40f, true, accent, ink, onConquer, cue, cued = true)
            ActionButton("Hold", "+1", "Hold, plus one point", Modifier.weight(1f), 40f, false, accent, ink, onHold, cue, cued = true)
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            ActionButton("Effect", "+1", "Card effect, plus one point", Modifier.weight(1f), 40f, false, accent, ink, onEffect, cue, cued = true)
            ActionButton("Fix", "−1", "Correct, minus one point", Modifier.weight(1f), 40f, false, accent, ink, onFix)
        }
    }
}

/**
 * Lights up under the finger and fades out after the tap (Okay, 2026-10-22: every tap needs an answer), shrinks a
 * little like the mock's `:active`, and a tap swells it a little before it settles, like iOS's Liquid Glass (Okay,
 * 2026-11-10). [content] draws the button for a light of 0 to 1.
 */
@Composable
private fun LitPress(
    onClick: () -> Unit, modifier: Modifier, label: String, enabled: Boolean = true, pressedScale: Float = 0.94f,
    swells: Boolean = true, content: @Composable BoxScope.(Float) -> Unit,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val light = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(pressed) { if (pressed) light.animateTo(1f, tween(60)) else light.animateTo(0f, tween(520, easing = RiftEase)) }
    val scale by animateFloatAsState(if (pressed) pressedScale else 1f, tween(250, easing = RiftEase), label = "press")
    val swell = remember { Animatable(1f) }
    Box(
        modifier
            .graphicsLayer { scaleX = scale * swell.value; scaleY = scale * swell.value }
            .clickable(source, indication = null, enabled = enabled, onClickLabel = label, role = Role.Button) {
                // A quick tap is over before the press lights up fully: flash once from full.
                scope.launch { light.snapTo(1f); light.animateTo(0f, tween(520, easing = RiftEase)) }
                if (swells) scope.launch { swell.tapSwell() }
                onClick()
            },
        contentAlignment = Alignment.Center,
    ) { content(light.value) }
}

/** The tap swell: a little bigger, then it settles (iOS `tapSwell`). */
private suspend fun Animatable<Float, AnimationVector1D>.tapSwell() {
    animateTo(1.08f, tween(120, easing = RiftEase))
    animateTo(1f, spring(dampingRatio = 0.45f, stiffness = 380f))
}

/**
 * Colour model C: Conquer is white with ink in the half's colour, the others dark with a light rim; over Legend art
 * ([art]) the mock's pills: Conquer filled in the half's colour and glowing, the others black 50 %. A tapped pill
 * lights up in the half's colour for a moment. A tap on the score sends a ring of that colour out from the +1 pills
 * at once and they give a little ([cue]; Fix stays out of it; Okay's pick, mock "C · Ripple", 2026-10-27): points go
 * here, not on the number.
 */
@Composable
private fun ActionButton(
    title: String, delta: String, label: String, modifier: Modifier, height: Float, filled: Boolean, accent: Color, ink: Color,
    onClick: () -> Unit, cue: Int = 0, cued: Boolean = false, art: Boolean = false,
) {
    val shape = RoundedCornerShape(50)
    val conquerInk = remember(accent) { SeatShade.deep(accent, 0.75f) }
    // The cue, once in 0.85 s: the ring's way out (0 to 1) and the pill's give (iOS `Ripple`).
    val ring = remember { Animatable(0f) }
    val give = remember { Animatable(1f) }
    val first = remember { booleanArrayOf(true) }
    LaunchedEffect(cue) {
        if (first[0]) { first[0] = false; return@LaunchedEffect }
        if (!cued) return@LaunchedEffect
        launch { ring.snapTo(0f); ring.animateTo(1f, tween(850, easing = Give)) }
        give.snapTo(1f)
        give.animateTo(0.965f, tween(136, easing = Give))
        give.animateTo(1.03f, tween(272, easing = Give))
        give.animateTo(1f, tween(442, easing = Give))
    }
    val press = modifier.height(height.dp)
        // The ring runs out 20 % wider and 60 % taller and fades; a soft wider stroke under it is its glow.
        .drawBehind {
            val r = ring.value
            if (r > 0f && r < 1f) {
                val corner = CornerRadius(size.height / 2)
                scale(1f + 0.2f * r, 1f + 0.6f * r) {
                    drawRoundRect(accent.copy(alpha = 0.18f * (1 - r)), cornerRadius = corner, style = Stroke(10.dp.toPx()))
                    drawRoundRect(accent.copy(alpha = 0.3f * (1 - r)), cornerRadius = corner, style = Stroke(5.dp.toPx()))
                    drawRoundRect(accent.copy(alpha = 1 - r), cornerRadius = corner, style = Stroke(2.5.dp.toPx()))
                }
            }
        }
        .graphicsLayer { scaleX = give.value; scaleY = give.value }
    LitPress(onClick, press, label) { pressed ->
        // Art's Conquer glows at rest like the mock; any pill glows while pressed.
        val light = if (art && filled) 0.45f + 0.35f * pressed else 0.5f * pressed
        val fill = when {
            filled && art -> lerp(accent, Color.White, 0.3f * pressed)
            filled -> lerp(Color.White, accent, 0.3f * pressed)
            else -> lerp(Color.Black.copy(alpha = if (art) 0.5f else 0.24f), accent, 0.9f * pressed)
        }
        Box(
            Modifier.matchParentSize()
                .let { if (light > 0f) it.dropShadow(shape, Shadow(radius = (26 + 12 * pressed).dp, color = accent.copy(alpha = light))) else it }
                .background(fill, shape)
                .let { if (filled) it else it.border(1.dp, lerp(Color.White.copy(alpha = if (art) 0.2f else 0.28f), accent, pressed), shape) },
        )
        val text = if (filled) (if (art) ink else conquerInk) else lerp(Color.White, ink, pressed)
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            BasicText(title, style = RiftType.Body.copy(fontWeight = FontWeight.SemiBold, fontSize = 13.sp, lineHeight = 15.sp, color = text))
            BasicText(
                delta,
                style = RiftType.Body.copy(fontWeight = FontWeight.Medium, fontSize = 10.sp, lineHeight = 12.sp, color = text.copy(alpha = if (filled) 0.62f else 0.66f)),
            )
        }
    }
}

/** "Game 2 · Series 1–0" over the winner's half, softly in after the line has swept. */
@Composable
fun ResultText(title: String, sub: String, accent: Color, modifier: Modifier = Modifier) {
    SoftIn(modifier, delayMs = 250, durationMs = 1300) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            BasicText(title, style = TextStyle(fontFamily = RiftType.Display, fontWeight = FontWeight.Black, fontSize = 52.sp, lineHeight = 52.sp, letterSpacing = 0.16.em, color = accent))
            Spacer(Modifier.height(6.dp))
            BasicText(sub, style = RiftType.Body.copy(fontSize = 13.sp, color = Color.White.copy(alpha = 0.82f)))
        }
    }
}

/** A question that waits on a half: your Won, Lost or Reset, or who starts after a lost game. */
@Composable
fun HalfQuestion(
    title: String, text: String, yes: String, no: String, accent: Color, ink: Color, onYes: () -> Unit, onNo: () -> Unit, modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(24.dp)
    // Yes answers only after a moment, so a tap meant for the action pills under the sheet cannot answer it (Okay, 2026-11-11).
    val shown = remember { SystemClock.uptimeMillis() }
    Rise(modifier) {
        // The sheet keeps taps beside its buttons; without a pointer input of its own they reach the pills under it.
        Column(
            Modifier.fillMaxWidth().pointerInput(Unit) { detectTapGestures {} }
                .background(Color(0xF50E0E0E), shape).border(1.dp, Color.White.copy(alpha = 0.14f), shape).padding(18.dp),
        ) {
            BasicText(title, style = RiftType.Body.copy(fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Color.White))
            Spacer(Modifier.height(6.dp))
            BasicText(text, style = RiftType.Body.copy(fontSize = 13.sp, lineHeight = 19.sp, color = Color.White.copy(alpha = 0.8f)))
            Spacer(Modifier.height(14.dp))
            // No over Conquer's side, Yes on the right like a system dialog.
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Pill(no, onNo, Modifier.weight(1f).height(46.dp))
                Pill(yes, { if (SystemClock.uptimeMillis() - shown >= SETTLE_MS) onYes() }, Modifier.weight(1f).height(46.dp), fill = accent, ink = ink)
            }
        }
    }
}

private const val SETTLE_MS = 400L

/**
 * After a lost game Riftbound lets the loser pick who starts the next one. Asked in your half either way, the phone's
 * owner taps it (Okay, 2026-11-10); [loser] is the opponent's name when they lost.
 */
@Composable
fun StartChoiceSheet(loser: String?, accent: Color, ink: Color, onLoserFirst: () -> Unit, onLoserSecond: () -> Unit, modifier: Modifier = Modifier) {
    if (loser == null) {
        HalfQuestion(
            "Go first or second?", "You lost the last game, so you choose who starts this one.", "I go first", "I go second",
            accent, ink, onLoserFirst, onLoserSecond, modifier,
        )
    } else {
        HalfQuestion(
            "Who goes first?", "$loser lost the last game and chooses who starts this one.", "I go first", "$loser goes first",
            accent, ink, onLoserSecond, onLoserFirst, modifier,
        )
    }
}

@Composable
fun HalfToast(text: String, modifier: Modifier = Modifier) {
    Rise(modifier) {
        BasicText(
            text,
            Modifier
                .background(Color(0xF50E0E0E), RoundedCornerShape(50))
                .border(BorderStroke(1.dp, Color.White.copy(alpha = 0.18f)), RoundedCornerShape(50))
                .padding(horizontal = 16.dp, vertical = 10.dp),
            style = RiftType.Body.copy(fontSize = 13.sp, color = Color.White),
        )
    }
}

/** The mocks' "soft" entrance: up from 18dp, from blur 10dp to sharp. */
@Composable
fun SoftIn(modifier: Modifier = Modifier, delayMs: Int = 0, durationMs: Int = 900, content: @Composable () -> Unit) {
    val t = remember { Animatable(0f) }
    LaunchedEffect(Unit) { t.animateTo(1f, tween(durationMs, delayMs, RiftEase)) }
    Box(modifier.graphicsLayer { alpha = t.value; translationY = 18.dp.toPx() * (1f - t.value) }.blur((10 * (1f - t.value)).dp, BlurredEdgeTreatment.Unbounded)) {
        content()
    }
}

/** Sheets and toasts rise 24dp into place. */
@Composable
fun Rise(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val t = remember { Animatable(0f) }
    LaunchedEffect(Unit) { t.animateTo(1f, tween(650, easing = RiftEase)) }
    Box(modifier.graphicsLayer { alpha = t.value; translationY = 24.dp.toPx() * (1f - t.value) }) { content() }
}

@Composable
fun NextGameButton(text: String, accent: Color, ink: Color, onClick: () -> Unit) {
    SoftIn(Modifier.fillMaxWidth(), delayMs = 600, durationMs = 1000) {
        Pill(
            text, onClick, Modifier.fillMaxWidth().height(54.dp), fill = accent, ink = ink,
            style = RiftType.Body.copy(fontWeight = FontWeight.Bold, fontSize = 15.sp),
        )
    }
}
