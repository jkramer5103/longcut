package io.github.norobb.longcut.voice

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager

/** Natürliche Stimme, wo das Modell geladen ist und rechtzeitig fertig wird, sonst die des Systems. */
fun createVoice(ctx: Context, gender: () -> Gender): Voice {
    val app = ctx.applicationContext
    val audio = app.getSystemService(AudioManager::class.java)
    val attrs = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
    val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(attrs).build()
    return Speaker(
        system = SystemTts(app, attrs, gender),
        neural = Supertonic(app.filesDir, attrs, gender),
        duck = { if (it) audio.requestAudioFocus(focus) else audio.abandonAudioFocusRequest(focus) },
        // Während eines Anrufs (auch VoIP) nie hineinsprechen.
        allowed = { audio.mode == AudioManager.MODE_NORMAL },
    )
}
