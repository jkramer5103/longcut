package io.github.norobb.longcut

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Binder
import android.os.Build
import android.os.IBinder
import android.os.Parcel
import android.os.Process
import android.system.Os
import androidx.core.content.FileProvider
import java.io.File
import kotlin.system.exitProcess
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import rikka.shizuku.Shizuku

/*
 * Android Auto only shows an app like this one if the system installer installed it and Play is named as its source.
 * `pm install -i` cannot do that (the initiator is the shell); the installer's own screen can, when the shell starts it.
 * Shizuku is what lets the app act as the shell.
 */

private const val PLAY_STORE = "com.android.vending"
const val SHIZUKU_APP = "moe.shizuku.privileged.api"
private const val APK = "application/vnd.android.package-archive"
private const val START = IBinder.FIRST_CALL_TRANSACTION
/** The transaction Shizuku sends to end a user service. */
private const val DESTROY = 16_777_115

/** What stands between the app and the car's screen. */
enum class CarStep { ON, GET_SHIZUKU, START_SHIZUKU, ALLOW, ALLOW_THERE, READY }

fun carStep(accepted: Boolean, installed: Boolean, running: Boolean, allowed: Boolean, refused: Boolean) = when {
    accepted -> CarStep.ON
    running && allowed -> CarStep.READY
    running -> if (refused) CarStep.ALLOW_THERE else CarStep.ALLOW
    installed -> CarStep.START_SHIZUKU
    else -> CarStep.GET_SHIZUKU
}

/** [system]: the system's package installer. */
fun carAccepts(initiating: String?, installing: String?, system: String?) =
    installing == PLAY_STORE && initiating != null && (initiating == system || initiating == PLAY_STORE)

private fun installer(pm: PackageManager, uri: Uri): ComponentName? {
    @Suppress("DEPRECATION")
    val ask = Intent(Intent.ACTION_INSTALL_PACKAGE).setDataAndType(uri, APK)
    return pm.resolveActivity(ask, PackageManager.MATCH_SYSTEM_ONLY)?.activityInfo?.let { ComponentName(it.packageName, it.name) }
}

object CarInstall {
    /** Whether Android Auto takes the installed app as it is. */
    fun accepted(ctx: Context): Boolean = runCatching {
        val pm = ctx.packageManager
        if (Build.VERSION.SDK_INT < 30) {
            @Suppress("DEPRECATION")
            return@runCatching pm.getInstallerPackageName(ctx.packageName) == PLAY_STORE
        }
        val from = pm.getInstallSourceInfo(ctx.packageName)
        val system = installer(pm, "content://${ctx.packageName}.share/share/a.apk".let(Uri::parse))?.packageName
        carAccepts(from.initiatingPackageName, from.installingPackageName, system)
    }.getOrDefault(false)

    // Shizuku throws from everything but the ping while it is not there.
    private fun running() = runCatching { Shizuku.pingBinder() && !Shizuku.isPreV11() }.getOrDefault(false)
    private fun allowed() = runCatching { Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED }.getOrDefault(false)

    fun ready() = running() && allowed()

    fun step(ctx: Context): CarStep {
        val running = running()
        return carStep(
            accepted(ctx),
            running || runCatching { ctx.packageManager.getPackageInfo(SHIZUKU_APP, 0) }.isSuccess,
            running,
            running && allowed(),
            running && runCatching { Shizuku.shouldShowRequestPermissionRationale() }.getOrDefault(false),
        )
    }

    fun askPermission() {
        runCatching { Shizuku.requestPermission(1) }
    }

    /** Opens Android's installer for [apk] as if Play had asked for it. False if that did not start. */
    suspend fun install(ctx: Context, apk: File): Boolean = runCatching {
        val uri = FileProvider.getUriForFile(ctx, "${ctx.packageName}.share", apk)
        val to = installer(ctx.packageManager, uri) ?: return false
        // Android 17 does not hand a grant made by the shell on to the installer: the app makes it itself.
        ctx.grantUriPermission(to.packageName, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val service = Shizuku.UserServiceArgs(ComponentName(ctx.packageName, InstallService::class.java.name))
            .daemon(false).processNameSuffix("install").version(BuildConfig.VERSION_CODE)
        val bound = CompletableDeferred<IBinder>()
        val connection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName, binder: IBinder) { bound.complete(binder) }
            override fun onServiceDisconnected(name: ComponentName) {}
        }
        try {
            Shizuku.bindUserService(service, connection)
            val binder = withTimeoutOrNull(15_000) { bound.await() } ?: return false
            withContext(Dispatchers.IO) { start(binder, uri.toString(), to.flattenToString()) }
        } finally {
            runCatching { Shizuku.unbindUserService(service, connection, true) }
        }
    }.getOrDefault(false)

    private fun start(service: IBinder, uri: String, installer: String): Boolean {
        val data = Parcel.obtain()
        val reply = Parcel.obtain()
        return try {
            data.writeString(uri)
            data.writeString(installer)
            service.transact(START, data, reply, 0) && reply.readInt() == 1
        } finally {
            data.recycle()
            reply.recycle()
        }
    }
}

/** Runs as the shell user in a process of its own, started by Shizuku. By hand instead of AIDL: it is one call. */
class InstallService : Binder() {
    override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean = when (code) {
        DESTROY -> exitProcess(0)
        START -> {
            val uri = data.readString().orEmpty()
            val installer = data.readString().orEmpty()
            // Shizuku on a rooted phone runs as root, and the installer silently turns away a caller without a package.
            if (Process.myUid() == Process.ROOT_UID) {
                Os.setgid(Process.SHELL_UID)
                Os.setuid(Process.SHELL_UID)
            }
            @Suppress("DEPRECATION")
            val am = ProcessBuilder(
                "am", "start", "-a", Intent.ACTION_INSTALL_PACKAGE, "-d", uri, "-t", APK, "-n", installer,
                "--es", Intent.EXTRA_INSTALLER_PACKAGE_NAME, PLAY_STORE,
            ).redirectErrorStream(true).start()
            val said = am.inputStream.bufferedReader().readText()
            // `am` can fail and still exit with 0.
            reply?.writeInt(if (am.waitFor() == 0 && "Error" !in said && "Exception" !in said) 1 else 0)
            true
        }
        else -> super.onTransact(code, data, reply, flags)
    }
}
