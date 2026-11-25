package pitopia.riftcount.proxies

import android.util.Log
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import pitopia.riftcount.data.Prefs
import pitopia.riftcount.decks.Segmented
import pitopia.riftcount.decks.WideButton
import pitopia.riftcount.platform.Haptic
import pitopia.riftcount.platform.Share
import pitopia.riftcount.platform.haptic
import pitopia.riftcount.ui.theme.RiftColors
import pitopia.riftcount.ui.theme.RiftType

private const val PAPER_KEY = "native.proxyPaper"
private val Note = RiftType.Body.copy(fontSize = 11.5.sp, lineHeight = 15.sp, color = Color.White.copy(alpha = 0.6f))

/**
 * The foot of the proxy sheets (iOS ProxyPrintBar): the paper (A4 or Letter, the region's at first), then Print,
 * which loads the pictures, writes the PDF and hands it to the share sheet (print, Drive, send).
 */
@Composable
fun ProxyPrintBar(cards: List<ProxySource>, title: String, onError: (String) -> Unit) {
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    var paper by remember { mutableStateOf(ProxyPaper.of(Prefs.string(PAPER_KEY, "")) ?: ProxyPaper.standard(Locale.getDefault().country)) }
    // Pictures loaded so far while a sheet is being made.
    var loaded by remember { mutableStateOf<Int?>(null) }
    val pages = ProxyLayout(paper).pages(cards.size)
    val label = loaded?.let { "Loading pictures · $it of ${cards.distinctBy { c -> c.id }.size}" }
        ?: "Print ${cards.size} ${if (cards.size == 1) "card" else "cards"} · $pages ${if (pages == 1) "page" else "pages"}"

    fun print() {
        if (loaded != null || cards.isEmpty()) return
        loaded = 0
        scope.launch {
            try {
                val pictures = ProxyPictures.load(cards) { loaded = it }
                val pdf = withContext(Dispatchers.Default) { ProxyPdf.make(cards.mapNotNull { pictures[it.id] }, paper, title) }
                val file = withContext(Dispatchers.IO) { Share.write(context, pdf, "Proxies", title, "pdf") }
                view.haptic(Haptic.Success)
                Share.send(context, file, "application/pdf", title)
            } catch (e: ProxyPictures.Missing) {
                view.haptic(Haptic.Warning)
                onError("No picture for ${e.names.take(2).joinToString()}${if (e.names.size > 2) " …" else ""}. Check the connection and try again.")
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Log.w("Proxies", "proxy sheet failed", e)
                view.haptic(Haptic.Warning)
                onError("The sheet could not be saved. Try again.")
            } finally {
                loaded = null
            }
        }
    }

    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Segmented(ProxyPaper.entries.map { it.label }, paper.ordinal, Modifier.width(148.dp), height = 36.dp) {
                paper = ProxyPaper.entries[it]
                Prefs.put(PAPER_KEY, paper.key)
            }
            BasicText("Print at 100 % (actual size), not fit to page.", Modifier.weight(1f).padding(start = 12.dp), style = Note, maxLines = 2)
        }
        WideButton(
            label, Modifier.padding(top = 10.dp).fillMaxWidth(), fill = RiftColors.You, ink = Color.Black,
            enabled = cards.isNotEmpty() && loaded == null, onClick = ::print,
        )
    }
}
