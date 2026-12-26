package io.github.norobb.longcut

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import io.github.norobb.longcut.data.Release
import io.github.norobb.longcut.data.RegionException
import io.github.norobb.longcut.data.fetch
import io.github.norobb.longcut.data.latest
import io.github.norobb.longcut.data.parseRelease
import io.github.norobb.longcut.data.sha256
import io.github.norobb.longcut.nav.Guide
import java.io.File
import java.io.IOException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/** NET: GitHub nicht erreichbar. BAD: Datei passt nicht. INSTALL: Android hat abgelehnt. */
enum class UpdateError { NET, BAD, INSTALL }

sealed interface UpdateState {
    data object Idle : UpdateState
    data object Checking : UpdateState
    data object Current : UpdateState
    data class Available(val release: Release) : UpdateState
    data class Downloading(val release: Release) : UpdateState
    data class Ready(val release: Release) : UpdateState
    /** [release]: what was being fetched or installed, so the dialog can say what went wrong and offer it again. */
    data class Failed(val error: UpdateError, val release: Release? = null) : UpdateState
}

private const val DAY_MS = 24 * 3600_000L

/** Sucht, lädt und prüft neue Fassungen. Installiert wird nur auf einen Tipp und nie während einer Führung. */
class Updater(private val app: Context) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val dir = File(app.cacheDir, "update")
    /** Die letzte Antwort; ihr Alter sagt, wann zuletzt gefragt wurde. */
    private val cache = File(dir, "latest.json")

    var state by mutableStateOf<UpdateState>(UpdateState.Idle)
        private set
    /** „Später“: bis zum nächsten Start nicht mehr melden. */
    var dismissed by mutableStateOf(false)

    private fun apk(r: Release) = File(dir, "${r.sha256}.apk")
    /** Gemerkt, damit eine unpassende Ausgabe nicht bei jedem Start erneut geladen wird. */
    private fun bad(r: Release) = File(dir, "${r.sha256}.bad")

    /** `manual` = auf Tipp; sonst höchstens einmal am Tag und nur mit eingeschaltetem „automatisch“. */
    fun check(manual: Boolean, auto: Boolean) {
        // Play updates the app itself; without a check nothing else here can be reached.
        if (BuildConfig.PLAY) return
        if (state is UpdateState.Checking || state is UpdateState.Downloading || Guide.state.value != null) return
        if (!manual && !auto) return
        if (manual) { dismissed = false; state = UpdateState.Checking }
        scope.launch {
            dir.mkdirs()
            val age = System.currentTimeMillis() - cache.lastModified()
            val bytes = try {
                if (manual || !cache.exists() || age !in 0 until DAY_MS) latest().also { cache.writeBytes(it ?: ByteArray(0)) }
                else cache.readBytes()
            } catch (_: IOException) {
                if (manual) state = UpdateState.Failed(UpdateError.NET)
                return@launch
            }
            val release = bytes?.let { parseRelease(it, BuildConfig.VERSION_NAME) }
            // Alte Pakete wegräumen.
            dir.listFiles()?.filter { it != cache && it.nameWithoutExtension != release?.sha256 }?.forEach { it.delete() }
            state = when {
                release == null -> UpdateState.Current
                apk(release).length() == release.size -> UpdateState.Ready(release)
                else -> UpdateState.Available(release)
            }
            val unmetered = !app.getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered
            if (release != null && auto && unmetered && state is UpdateState.Available && !bad(release).exists()) download(release)
        }
    }

    fun download(r: Release) {
        if (state is UpdateState.Downloading || Guide.state.value != null) return
        state = UpdateState.Downloading(r)
        scope.launch {
            val part = File(dir, "${r.sha256}.part")
            state = try {
                dir.mkdirs()
                fetch(r.url, part, r.size, {}, {})
                if (sha256(part) != r.sha256 || !fits(part) || !part.renameTo(apk(r))) {
                    part.delete()
                    bad(r).createNewFile()
                    UpdateState.Failed(UpdateError.BAD, r)
                } else UpdateState.Ready(r)
            } catch (_: RegionException) {
                UpdateState.Failed(UpdateError.BAD, r)
            } catch (_: IOException) {
                UpdateState.Failed(UpdateError.NET, r)
            }
        }
    }

    /** Dieselbe App, eine höhere Nummer und dasselbe Zertifikat wie installiert. */
    private fun fits(f: File): Boolean {
        @Suppress("DEPRECATION")
        val flags = PackageManager.GET_SIGNING_CERTIFICATES or PackageManager.GET_SIGNATURES
        val pm = app.packageManager
        val old = pm.getPackageInfo(app.packageName, flags)
        val new = pm.getPackageArchiveInfo(f.path, flags) ?: return false
        @Suppress("DEPRECATION")
        fun signers(p: PackageInfo) = (p.signingInfo?.apkContentsSigners ?: p.signatures).orEmpty().map { it.toCharsString() }.toSet()
        return new.packageName == app.packageName && new.longVersionCode > old.longVersionCode &&
            signers(new).isNotEmpty() && signers(new) == signers(old)
    }

    fun install(r: Release) {
        if (Guide.state.value != null) return
        state = UpdateState.Ready(r)
        scope.launch {
            try {
                val installer = app.packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                params.setAppPackageName(app.packageName)
                if (Build.VERSION.SDK_INT >= 31) params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
                val id = installer.createSession(params)
                installer.openSession(id).use { session ->
                    session.openWrite("longcut.apk", 0, r.size).use { out ->
                        apk(r).inputStream().use { it.copyTo(out) }
                        session.fsync(out)
                    }
                    // Veränderlich, weil das System den Stand hineinschreibt; das Ziel steht fest.
                    val mutable = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                    val done = PendingIntent.getBroadcast(app, id, Intent(app, UpdateReceiver::class.java), PendingIntent.FLAG_UPDATE_CURRENT or mutable)
                    session.commit(done.intentSender)
                }
            } catch (_: IOException) {
                state = UpdateState.Failed(UpdateError.INSTALL, r)
            } catch (_: SecurityException) {
                state = UpdateState.Failed(UpdateError.INSTALL, r)
            }
        }
    }

    fun failed() { state = UpdateState.Failed(UpdateError.INSTALL, (state as? UpdateState.Ready)?.release) }
}

/** Antwort des Paket-Installers: nachfragen lassen oder den Fehler zeigen. */
class UpdateReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, i: Intent) {
        when (i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val ask = i.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
                ctx.startActivity(ask.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            PackageInstaller.STATUS_SUCCESS, PackageInstaller.STATUS_FAILURE_ABORTED -> {}
            else -> (ctx.applicationContext as App).updater.failed()
        }
    }
}
