package io.github.norobb.longcut.ui.settings

import android.content.Intent
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import io.github.norobb.longcut.data.ReportKind
import io.github.norobb.longcut.data.SHOWN_VERSION
import io.github.norobb.longcut.data.issueUrl
import io.github.norobb.longcut.data.reportBody
import io.github.norobb.longcut.data.reportDetails
import io.github.norobb.longcut.ui.AppModel
import io.github.norobb.longcut.ui.Sign
import io.github.norobb.longcut.ui.sign.Option
import io.github.norobb.longcut.ui.sign.Picker
import io.github.norobb.longcut.ui.sign.PlainButton
import io.github.norobb.longcut.ui.sign.SwitchRow

/** `route` = profile and kind of the route the report is about. */
@Composable
fun ReportPage(m: AppModel, route: String?) {
    val ctx = LocalContext.current
    val web = LocalUriHandler.current
    val details = reportDetails(
        SHOWN_VERSION, "${Build.MANUFACTURER} ${Build.MODEL}", "${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
        LocalConfiguration.current.locales[0].toLanguageTag(), m.regions.orEmpty().map { it.name }, route,
    )
    ReportContent(
        details, m.crash, if (route == null) ReportKind.BUG else ReportKind.ROUTE, m::back,
        sending = m.sending, onSend = m::sendReport,
        onGitHub = { url, withCrash ->
            if (runCatching { web.openUri(url) }.isSuccess && withCrash) m.crashHandled()
        },
        onShare = { text, withCrash ->
            val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
            if (runCatching { ctx.startActivity(Intent.createChooser(send, null)) }.isSuccess && withCrash) m.crashHandled()
        },
    )
}

@Composable
fun ReportContent(
    details: String,
    /** The kept trace of the last crash. */
    crash: String?,
    start: ReportKind = ReportKind.BUG,
    onBack: () -> Unit = {},
    onGitHub: (url: String, withCrash: Boolean) -> Unit = { _, _ -> },
    onShare: (text: String, withCrash: Boolean) -> Unit = { _, _ -> },
    scrollTo: Int = 0,
    sending: AppModel.Sending? = null,
    onSend: (ReportKind, body: String, withCrash: Boolean) -> Unit = { _, _, _ -> },
) {
    var kind by rememberSaveable { mutableStateOf(start) }
    var what by rememberSaveable { mutableStateOf("") }
    var attach by rememberSaveable { mutableStateOf(true) }
    val names = listOf(R.string.report_bug, R.string.report_route, R.string.report_idea).map { stringResource(it) }
    val log = crash?.takeIf { attach && kind == ReportKind.BUG }.orEmpty()
    val side = Modifier.fillMaxWidth().padding(horizontal = 16.dp)
    ListPage(stringResource(R.string.report_title), onBack, rememberLazyListState(scrollTo)) {
        item {
            Picker(ReportKind.entries.map { Option(it, names[it.ordinal]) }, kind, { kind = it }, Modifier.fillMaxWidth(), column = true)
        }
        item {
            val ask = when (kind) { ReportKind.BUG -> R.string.report_what_bug; ReportKind.ROUTE -> R.string.report_what_route; ReportKind.IDEA -> R.string.report_what_idea }
            OutlinedTextField(
                what, { what = it.take(3000) }, Modifier.fillMaxWidth().padding(top = 12.dp), label = { Text(stringResource(ask)) },
                minLines = 4, shape = RoundedCornerShape(12.dp), keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            )
        }
        if (crash != null && kind == ReportKind.BUG) item {
            SwitchRow(stringResource(R.string.report_attach), attach, { attach = it }, side, stringResource(R.string.report_attach_hint))
        }
        // An idea needs nothing about the phone: its form has no field for it.
        if (kind != ReportKind.IDEA) {
            header { stringResource(R.string.report_added) }
            item {
                SelectionContainer {
                    Column(Modifier.fillMaxWidth().background(Sign.sheetHigh, RoundedCornerShape(12.dp)).padding(12.dp), Arrangement.spacedBy(12.dp)) {
                        Text(details, style = MaterialTheme.typography.bodyMedium)
                        if (log.isNotEmpty()) Text(log.trimEnd(), style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
        item {
            Column(Modifier.fillMaxWidth().padding(top = 20.dp), Arrangement.spacedBy(12.dp)) {
                Text(stringResource(R.string.report_public), side, style = MaterialTheme.typography.bodyLarge)
                if (kind == ReportKind.ROUTE) Text(stringResource(R.string.report_where), side, style = MaterialTheme.typography.bodyLarge)
                val body = reportBody(kind, what, details, log)
                // Of what is on the page now; a changed report may be sent again.
                val mine = sending?.takeIf { it.kind == kind && it.body == body }
                val busy = sending != null && sending.ok == null
                PlainButton(
                    { onSend(kind, body, log.isNotEmpty()) }, Modifier.fillMaxWidth(),
                    enabled = !busy && mine?.ok != true && (what.isNotBlank() || log.isNotEmpty()), filled = true,
                ) {
                    if (mine?.ok == true) Icon(painterResource(R.drawable.ic_check), null)
                    Text(stringResource(if (mine != null && mine.ok == null) R.string.report_sending else R.string.report_send))
                }
                mine?.ok?.let {
                    Text(
                        stringResource(if (it) R.string.report_sent else R.string.report_failed),
                        side.semantics { liveRegion = LiveRegionMode.Polite },
                        color = if (it) Sign.ink else Sign.rowan, style = MaterialTheme.typography.titleMedium,
                    )
                }
                PlainButton({ onGitHub(issueUrl(kind, what, details, log), log.isNotEmpty()) }, Modifier.fillMaxWidth()) {
                    Icon(painterResource(R.drawable.ic_open), null)
                    Text(stringResource(R.string.report_github))
                }
                val title = names[kind.ordinal]
                PlainButton(
                    { onShare(listOf(title, what, details.takeIf { kind != ReportKind.IDEA }.orEmpty(), log).filter { it.isNotBlank() }.joinToString("\n\n"), log.isNotEmpty()) },
                    Modifier.fillMaxWidth(),
                ) {
                    Icon(painterResource(R.drawable.ic_share), null)
                    Text(stringResource(R.string.report_share))
                }
            }
        }
    }
}
