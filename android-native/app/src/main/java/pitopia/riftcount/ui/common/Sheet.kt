package pitopia.riftcount.ui.common

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import kotlinx.coroutines.launch
import pitopia.riftcount.ui.theme.RiftColors
import pitopia.riftcount.ui.theme.RiftEase

private val SheetShape = RoundedCornerShape(28.dp)
private val Sink = CubicBezierEasing(0.4f, 0f, 1f, 1f)

/** The pull handle at the sheet's top. */
@Composable
private fun ColumnScope.Grabber() {
    Box(
        Modifier.align(Alignment.CenterHorizontally).padding(bottom = 12.dp).size(40.dp, 4.dp)
            .background(Color.White.copy(alpha = 0.24f), RoundedCornerShape(2.dp)),
    )
}

/**
 * The mocks' bottom sheet: its own window so it covers the tab bar, rises 40dp in (600ms), sinks out (260ms).
 * [content] gets `close`, which plays the exit before [onDismiss]; [overlay] draws above the scrim (toasts).
 * Pulled down from the top of its content it follows the finger and closes past 120dp or on a downward fling,
 * like iOS sheets (Okay, 2026-10-26: only the back button closed it). A [footer] (a print bar, the export
 * buttons) stays at the sheet's foot while the content scrolls above it.
 */
@Composable
fun Sheet(
    label: String,
    onDismiss: () -> Unit,
    overlay: @Composable BoxScope.() -> Unit = {},
    footer: (@Composable ColumnScope.(close: () -> Unit) -> Unit)? = null,
    content: @Composable ColumnScope.(close: () -> Unit) -> Unit,
) {
    val t = remember { Animatable(0f) }
    var closing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val close: () -> Unit = {
        if (!closing) {
            closing = true
            scope.launch {
                t.animateTo(0f, tween(260, easing = Sink))
                onDismiss()
            }
        }
    }
    var pulled by remember { mutableFloatStateOf(0f) }
    val far = with(LocalDensity.current) { 120.dp.toPx() }
    val closeNow by rememberUpdatedState(close)
    val pull = remember {
        object : NestedScrollConnection {
            // Pulled down, the sheet goes back up before its content scrolls again.
            override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
                if (available.y >= 0f || pulled <= 0f) return Offset.Zero
                val used = maxOf(available.y, -pulled)
                pulled += used
                return Offset(0f, used)
            }

            // At the top of its content, a downward drag takes the sheet along.
            override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
                if (available.y <= 0f || source != NestedScrollSource.UserInput || closing) return Offset.Zero
                pulled += available.y
                return Offset(0f, available.y)
            }

            override suspend fun onPreFling(available: Velocity): Velocity {
                if (pulled <= 0f) return Velocity.Zero
                if (pulled > far || available.y > 1500f) closeNow() else animate(pulled, 0f, animationSpec = tween(300, easing = RiftEase)) { v, _ -> pulled = v }
                return available
            }
        }
    }
    Dialog(
        onDismissRequest = close,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false, dismissOnClickOutside = false),
    ) {
        val window = (LocalView.current.parent as? DialogWindowProvider)?.window
        SideEffect { window?.setDimAmount(0f) }
        LaunchedEffect(Unit) { t.animateTo(1f, tween(600, easing = RiftEase)) }
        Box(Modifier.fillMaxSize()) {
            Box(
                Modifier.fillMaxSize().graphicsLayer { alpha = t.value }.background(Color.Black.copy(alpha = 0.62f))
                    .clickable(remember { MutableInteractionSource() }, indication = null, onClick = close),
            )
            val frame = Modifier.align(Alignment.BottomCenter).statusBarsPadding().navigationBarsPadding().imePadding()
                .padding(10.dp).fillMaxWidth()
                .graphicsLayer { alpha = t.value; translationY = pulled + 40.dp.toPx() * (1f - t.value) }
                .background(RiftColors.Sheet, SheetShape).border(1.dp, Color.White.copy(alpha = 0.12f), SheetShape)
                .clickable(remember { MutableInteractionSource() }, indication = null) {}
                .semantics { paneTitle = label }
            if (footer == null) {
                Column(
                    frame.nestedScroll(pull).verticalScroll(rememberScrollState())
                        .padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = 20.dp),
                ) {
                    Grabber()
                    content(close)
                }
            } else {
                Column(frame) {
                    Column(
                        Modifier.weight(1f, fill = false).nestedScroll(pull).verticalScroll(rememberScrollState())
                            .padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = 12.dp),
                    ) {
                        Grabber()
                        content(close)
                    }
                    Column(
                        Modifier.fillMaxWidth()
                            .drawBehind { drawRect(Color.White.copy(alpha = 0.08f), size = Size(size.width, 1.dp.toPx())) }
                            .padding(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 20.dp),
                    ) { footer(close) }
                }
            }
            overlay()
        }
    }
}
