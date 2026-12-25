package io.github.norobb.longcut.nav

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.SystemClock
import io.github.norobb.longcut.App
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Fix
import io.github.norobb.longcut.core.NavEvent
import io.github.norobb.longcut.core.RouteReq
import io.github.norobb.longcut.data.fixes
import io.github.norobb.longcut.ui.clock
import io.github.norobb.longcut.ui.distance
import io.github.norobb.longcut.ui.icon
import io.github.norobb.longcut.ui.minutes
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

private const val ID = 1
private const val CHANNEL = "guide"
private const val STOP = "io.github.norobb.longcut.guide.STOP"
private const val VOICE = "io.github.norobb.longcut.guide.VOICE"

/** Führt auch bei ausgeschaltetem Bildschirm: Standort → Kern → [Guide.state], Ansagen, Benachrichtigung. */
class GuideService : Service() {
    private val scope = MainScope()
    private var job: Job? = null
    /** Fix und Routentausch nacheinander, sonst überschreibt eine alte Antwort die neue Route. */
    private val nav = Mutex()
    private lateinit var announcer: Announcer
    private val app get() = application as App

    private var lastFix = 0L
    private var lastSave = 0L
    private var lastReroute = 0L
    private var shown = ""

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        announcer = Announcer(this)
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, getString(R.string.guide_channel), NotificationManager.IMPORTANCE_LOW),
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            STOP -> { Guide.stop(this); stopSelf(); return START_NOT_STICKY }
            VOICE -> { Guide.state.value?.let { setVoice(!it.voice) }; return START_STICKY }
        }
        // Neustart durch das System: Der Prozess ist neu, der Zustand liegt nur noch in der Session.
        if (Guide.state.value == null) app.store.session()?.takeUnless { expired(it, System.currentTimeMillis()) }
            ?.let { Guide.state.value = GuideState(it, voice = app.store.settings().voice) }
        try {
            // Muss auch dann kommen, wenn gleich wieder beendet wird.
            startForeground(ID, notification(Guide.state.value), ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
        } catch (e: RuntimeException) {
            // Aus dem Hintergrund verbietet Android Standortdienste; die App setzt beim Öffnen fort.
            Guide.state.value = null
            stopSelf()
            return START_NOT_STICKY
        }
        if (Guide.state.value == null) { stopSelf(); return START_NOT_STICKY }
        run()
        return START_STICKY
    }

    private fun run() {
        job?.cancel()
        job = scope.launch {
            lastFix = SystemClock.elapsedRealtime()
            nav.withLock { restart() }
            launch {
                while (true) {
                    delay(1_000)
                    val s = Guide.state.value ?: continue
                    if (!s.weakGps && SystemClock.elapsedRealtime() - lastFix > NO_GPS_MS) {
                        Guide.state.value = s.copy(weakGps = true)
                        announce(listOf(NavEvent.WeakGps))
                    }
                }
            }
            launch {
                // Ton auch aus der Oberfläche: Benachrichtigung und laufende Ansage folgen.
                var voice = Guide.state.value?.voice
                Guide.state.collect { s ->
                    if (s != null && s.voice != voice) { voice = s.voice; if (!s.voice) announcer.hush() }
                    update(s)
                }
            }
            fixes(this@GuideService, 1_000).collect { onFix(it) }
        }
    }

    private suspend fun restart() {
        val s = Guide.state.value?.session ?: return
        try { app.core.navStart(s.route, s.profile, s.state) } catch (_: CoreError) {}
    }

    private suspend fun onFix(fix: Fix) {
        // Der zuletzt bekannte Standort kann Stunden alt sein.
        if (SystemClock.elapsedRealtime() - fix.elapsedMs > 30_000) return
        lastFix = SystemClock.elapsedRealtime()
        nav.withLock {
            val view = try {
                app.core.navFix(fix)
            } catch (_: CoreError) {
                restart()
                return
            }
            val old = Guide.state.value ?: return
            val moving = fix.bearing?.takeIf { (fix.speed ?: 0.0) > 0.7 }
            val jump = jumped(old.session.profile, old.session.state, view.state, fix.speed)
            val next = old.copy(
                session = old.session.copy(state = view.state, skippedM = old.session.skippedM + jump),
                view = view,
                fix = fix,
                heading = moving ?: if (view.offRoute) old.heading else view.bearing,
                weakGps = NavEvent.WeakGps in view.events || (old.weakGps && fix.acc > 30),
            )
            Guide.state.value = next
            if (view.step != old.view?.step || lastFix - lastSave >= 10_000) {
                app.store.save(next.session)
                lastSave = lastFix
            }
            // Schwaches GPS nur beim Wechsel melden, nicht bei jedem Fix.
            announce(view.events.filter { it != NavEvent.WeakGps || !old.weakGps })
            if (view.state.arrived || NavEvent.Arrived in view.events) {
                Guide.end(this, arrived = true)
                return
            }
        }
        reroute(fix)
    }

    private fun reroute(fix: Fix) {
        val s = Guide.state.value ?: return
        val now = SystemClock.elapsedRealtime()
        if (!mayReroute(s.session.route.kind, s.view?.offRoute == true, s.rerouting, now, lastReroute)) return
        lastReroute = now
        Guide.state.value = s.copy(rerouting = true)
        // Kind des laufenden Jobs: stirbt mit der Führung, hält aber die Standorte nicht auf.
        scope.launch(job!!) {
            val route = try {
                app.core.route(
                    RouteReq(
                        fix.at, s.session.route.line.last(), s.session.profile, app.store.settings().taste,
                        System.currentTimeMillis() / 1000, only = s.session.route.kind, heading = fix.bearing,
                    ),
                ).routes.firstOrNull()
            } catch (_: CoreError) {
                null
            }
            nav.withLock {
                val cur = Guide.state.value ?: return@withLock
                // Ohne neue Route oder wieder auf der alten: alles bleibt, die Anzeige führt zurück.
                if (route == null || cur.view?.offRoute != true) {
                    Guide.state.value = cur.copy(rerouting = false)
                    return@withLock
                }
                val walked = head(cur.session.route, cur.session.state?.m ?: 0.0)
                val session = cur.session.copy(route = route, state = carried(cur.session.state), done = joined(cur.session.done, walked))
                val view = try { app.core.navStart(route, session.profile, session.state) } catch (_: CoreError) { null }
                if (view == null) {
                    restart()
                    Guide.state.value = cur.copy(rerouting = false)
                    return@withLock
                }
                Guide.state.value = cur.copy(session = session, view = view, rerouting = false, heading = view.bearing)
                app.store.save(session)
                if (cur.voice) announcer.say(getString(R.string.guide_new_route))
                announcer.buzz(Buzz.TICK)
            }
        }
    }

    private fun announce(events: List<NavEvent>) {
        val s = Guide.state.value ?: return
        val list = ordered(events)
        // Ein Muster je Standort, sonst bricht das zweite das erste ab.
        list.firstNotNullOfOrNull { e ->
            when (e) {
                is NavEvent.TurnAhead -> s.session.route.steps.getOrNull(e.step)?.let { buzz(it.turn) }
                is NavEvent.PoiAhead -> Buzz.TICK
                NavEvent.OffRoute, NavEvent.WeakGps -> Buzz.ALERT
                NavEvent.Arrived -> Buzz.ARRIVE
                NavEvent.BackOnRoute -> Buzz.TICK
            }
        }?.let(announcer::buzz)
        if (s.voice) list.forEach { e -> resources.spoken(e, s.session.route, s.session.profile, s.fix?.speed)?.let(announcer::say) }
    }

    private fun setVoice(on: Boolean) {
        Guide.voice(on)
        app.store.save(app.store.settings().copy(voice = on))
    }

    private fun update(s: GuideState?) {
        if (s == null) return
        val key = describe(s).let { "${it.title}|${it.text}|${it.short}|${it.progress / 20}|${s.voice}" }
        if (key == shown) return
        shown = key
        getSystemService(NotificationManager::class.java).notify(ID, notification(s))
    }

    private class Lines(val title: String, val text: String, val short: String, val icon: Int, val progress: Int, val total: Int)

    private fun describe(s: GuideState): Lines {
        val v = s.view ?: return Lines(getString(R.string.guide_waiting), "", "", R.drawable.ic_gps, 0, s.session.route.lenM.toInt())
        val step = s.session.route.steps.getOrNull(v.step)
        val total = s.session.route.lenM.toInt().coerceAtLeast(1)
        val rest = getString(
            R.string.guide_note_rest,
            resources.minutes(v.leftS), resources.distance(v.leftM), clock(this, System.currentTimeMillis() + (v.leftS * 1000).toLong()),
        )
        val title = when {
            s.rerouting -> getString(R.string.guide_rerouting)
            v.offRoute -> getString(R.string.guide_off_route)
            step == null -> getString(R.string.guide_straight)
            else -> getString(R.string.guide_note_step, if (v.stepDistM < 20) getString(R.string.guide_now) else resources.distance(v.stepDistM), resources.instruction(step))
        }
        val text = if (s.weakGps) getString(R.string.guide_weak_gps) else rest
        val icon = if (v.offRoute) R.drawable.ic_warning else step?.turn?.icon ?: R.drawable.ic_t_straight
        val short = if (v.offRoute) "" else if (v.stepDistM < 20) getString(R.string.guide_now) else resources.distance(v.stepDistM)
        return Lines(title, text, short, icon, (total - v.leftM.toInt()).coerceIn(0, total), total)
    }

    private fun notification(s: GuideState?): Notification {
        val open = PendingIntent.getActivity(this, 0, packageManager.getLaunchIntentForPackage(packageName), PendingIntent.FLAG_IMMUTABLE)
        val b = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_mark)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_NAVIGATION)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
        if (Build.VERSION.SDK_INT >= 31) b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        if (s == null) return b.setContentTitle(getString(R.string.guide_waiting)).build()
        val l = describe(s)
        b.setSmallIcon(l.icon).setContentTitle(l.title).setContentText(l.text)
        fun action(a: String, icon: Int, label: Int) = b.addAction(
            Notification.Action.Builder(
                Icon.createWithResource(this, icon), getString(label),
                PendingIntent.getService(this, 0, Intent(this, GuideService::class.java).setAction(a), PendingIntent.FLAG_IMMUTABLE),
            ).build(),
        )
        action(VOICE, if (s.voice) R.drawable.ic_mute else R.drawable.ic_voice, if (s.voice) R.string.guide_voice_off else R.string.guide_voice_on)
        action(STOP, R.drawable.ic_close, R.string.guide_end)
        if (Build.VERSION.SDK_INT >= 36) {
            b.setStyle(
                Notification.ProgressStyle()
                    .addProgressSegment(Notification.ProgressStyle.Segment(l.total.coerceAtLeast(1)))
                    .setProgress(l.progress)
                    .setProgressTrackerIcon(Icon.createWithResource(this, s.session.profile.icon)),
            )
            if (l.short.isNotEmpty()) b.setShortCriticalText(l.short)
            // Als Extra: die Methode dazu gibt es erst ab 36.1.
            b.addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
        } else {
            b.setProgress(l.total, l.progress, s.view == null)
        }
        return b.build()
    }

    override fun onDestroy() {
        scope.cancel()
        announcer.close()
        // Blockiert nur kurz und verhindert, dass es eine gleich neu gestartete Führung trifft.
        runBlocking { runCatching { app.core.navStop() } }
        super.onDestroy()
    }
}
