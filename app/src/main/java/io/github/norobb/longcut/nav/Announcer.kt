package io.github.norobb.longcut.nav

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener

/** Sprache und Vibration der Führung. Alle Aufrufe im Main-Thread. */
class Announcer(ctx: Context) {
    private val audio = ctx.getSystemService(AudioManager::class.java)
    private val vibrator = ctx.getSystemService(Vibrator::class.java)
    private val main = Handler(Looper.getMainLooper())
    private val speechAttrs = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(speechAttrs).build()

    private var ready = false
    private var closing = false
    private var open = 0
    private val waiting = mutableListOf<String>()
    private val tts: TextToSpeech = TextToSpeech(ctx.applicationContext) { status -> main.post { onReady(status, ctx) } }

    private fun onReady(status: Int, ctx: Context) {
        if (status != TextToSpeech.SUCCESS) return
        tts.language = ctx.resources.configuration.locales[0]
        tts.setAudioAttributes(speechAttrs)
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String) {}
            override fun onDone(id: String) { main.post(::done) }
            @Deprecated("Alt", ReplaceWith("onError(id, code)"))
            override fun onError(id: String) { main.post(::done) }
            override fun onStop(id: String, interrupted: Boolean) { main.post(::done) }
        })
        ready = true
        waiting.forEach(::speak)
        waiting.clear()
    }

    fun say(text: String) {
        // Während eines Anrufs (auch VoIP) nie hineinsprechen; die Vibration bleibt.
        if (audio.mode != AudioManager.MODE_NORMAL) return
        if (ready) speak(text) else waiting += text
    }

    private fun speak(text: String) {
        audio.requestAudioFocus(focus)
        if (tts.speak(text, TextToSpeech.QUEUE_ADD, null, text) == TextToSpeech.SUCCESS) open++ else if (open == 0) audio.abandonAudioFocusRequest(focus)
    }

    private fun done() {
        if (--open > 0) return
        open = 0
        audio.abandonAudioFocusRequest(focus)
        if (closing) shutdown()
    }

    /** Stumm schalten wirkt sofort. */
    fun hush() {
        waiting.clear()
        if (ready) tts.stop()
    }

    fun buzz(b: Buzz) {
        @Suppress("DEPRECATION") // Der Ersatz braucht API 33; die Nutzungsart lässt auch im Hintergrund vibrieren.
        vibrator.vibrate(
            VibrationEffect.createWaveform(b.ms, -1),
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_REQUEST).build(),
        )
    }

    /** Die letzte Ansage („Du bist da“) darf noch zu Ende klingen. */
    fun close() {
        closing = true
        if (open == 0 && waiting.isEmpty()) shutdown() else main.postDelayed(::shutdown, 10_000)
    }

    private fun shutdown() {
        ready = false
        audio.abandonAudioFocusRequest(focus)
        tts.shutdown()
    }
}
