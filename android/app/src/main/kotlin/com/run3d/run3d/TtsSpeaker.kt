package com.run3d.run3d

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import java.util.Locale

/**
 * 화면이 꺼져 있어도 끊기지 않도록 앱 프로세스에 붙어 사는 네이티브 TTS.
 *
 * - TextToSpeech 를 Activity 가 아니라 applicationContext 로 만들어 Activity 수명과 분리한다.
 *   실시간 러닝 중에는 geolocator 포그라운드 위치 서비스가 프로세스를 살려 두므로
 *   화면이 꺼지거나 앱이 백그라운드로 가도 발화가 유지된다.
 * - AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE 로 내비게이션 안내와 같은 오디오 경로를 쓴다.
 * - 발화할 때 AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK 로 음악·팟캐스트를 잠깐 줄이고 안내한다.
 * - 한국어(ko-KR) 음성을 우선하고, 없으면 기기 기본 음성으로 대체한다.
 *   TTS 미설치·초기화 실패·발화 오류가 나도 크래시 없이 false 로 돌려준다.
 *
 * 모든 공개 메서드는 메인 스레드에서 호출된다(MethodChannel 핸들러).
 */
object TtsSpeaker {
    private const val TAG = "Run3dTts"
    private const val INIT_TIMEOUT_MS = 4000L
    private const val RELEASE_FOCUS_DELAY_MS = 400L

    enum class InitState { NONE, INITIALIZING, READY, FAILED }

    private data class Utterance(val text: String, val flush: Boolean)

    private val mainHandler = Handler(Looper.getMainLooper())

    private var appContext: Context? = null
    private var tts: TextToSpeech? = null
    private var state = InitState.NONE
    private var koreanAvailable = false
    private var languageTag: String? = null
    private var audioAttributes: AudioAttributes? = null
    private var focusRequest: AudioFocusRequest? = null
    private var initToken = 0
    private var utteranceCounter = 0

    private val pending = ArrayDeque<Utterance>()
    private val readyCallbacks = mutableListOf<(Boolean) -> Unit>()

    private val releaseFocusRunnable = Runnable {
        val engine = tts ?: return@Runnable
        if (state == InitState.READY && !engine.isSpeaking) {
            abandonFocus()
        }
    }

    /** [text] 를 읽도록 예약한다. TTS 가 없으면 초기화를 시도하고 실패해도 앱은 멈추지 않는다. */
    fun speak(context: Context, text: String, flush: Boolean): Boolean {
        if (text.isBlank()) return false
        val ctx = context.applicationContext
        mainHandler.post {
            appContext = ctx
            when (state) {
                InitState.READY -> speakNow(text, flush)
                InitState.INITIALIZING -> pending.addLast(Utterance(text, flush))
                InitState.NONE, InitState.FAILED -> {
                    pending.addLast(Utterance(text, flush))
                    startInit(ctx)
                }
            }
        }
        return true
    }

    /** TTS 엔진 초기화를 기다린 뒤 [callback] 으로 준비 여부를 알려 준다. */
    fun ensureReady(context: Context, callback: (Boolean) -> Unit) {
        val ctx = context.applicationContext
        mainHandler.post {
            appContext = ctx
            when (state) {
                InitState.READY -> callback(true)
                InitState.INITIALIZING -> readyCallbacks.add(callback)
                InitState.NONE, InitState.FAILED -> {
                    readyCallbacks.add(callback)
                    startInit(ctx)
                }
            }
        }
    }

    /** 지금 읽고 있거나 대기 중인 안내를 모두 멈춘다. */
    fun stop() {
        mainHandler.post {
            pending.clear()
            mainHandler.removeCallbacks(releaseFocusRunnable)
            try {
                tts?.stop()
            } catch (t: Throwable) {
                Log.w(TAG, "stop failed", t)
            }
            abandonFocus()
        }
    }

    fun status(): Map<String, Any?> = mapOf(
        "state" to state.name,
        "ready" to (state == InitState.READY),
        "korean" to koreanAvailable,
        "language" to languageTag,
    )

    private fun startInit(ctx: Context) {
        state = InitState.INITIALIZING
        val token = ++initToken
        try {
            tts?.shutdown()
        } catch (_: Throwable) {
        }
        tts = null

        mainHandler.postDelayed({
            if (token == initToken && state == InitState.INITIALIZING) {
                Log.w(TAG, "TextToSpeech init timed out")
                finishInit(false)
            }
        }, INIT_TIMEOUT_MS)

        try {
            tts = TextToSpeech(ctx) { initStatus ->
                if (token != initToken) return@TextToSpeech
                finishInit(initStatus == TextToSpeech.SUCCESS)
            }
        } catch (t: Throwable) {
            Log.w(TAG, "TextToSpeech creation failed", t)
            finishInit(false)
        }
    }

    private fun finishInit(ok: Boolean) {
        if (state != InitState.INITIALIZING) return
        val engine = tts
        if (!ok || engine == null) {
            state = InitState.FAILED
            pending.clear()
            notifyReady(false)
            return
        }

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        audioAttributes = attrs
        try {
            engine.setAudioAttributes(attrs)
        } catch (t: Throwable) {
            Log.w(TAG, "setAudioAttributes failed", t)
        }

        // 한국어 음성 우선. 없으면 기기 기본 음성으로 대체한다.
        var langResult = try {
            engine.setLanguage(Locale.KOREA)
        } catch (_: Throwable) {
            TextToSpeech.LANG_NOT_SUPPORTED
        }
        if (langResult == TextToSpeech.LANG_MISSING_DATA || langResult == TextToSpeech.LANG_NOT_SUPPORTED) {
            koreanAvailable = false
            langResult = try {
                engine.setLanguage(Locale.getDefault())
            } catch (_: Throwable) {
                TextToSpeech.LANG_NOT_SUPPORTED
            }
        } else {
            koreanAvailable = true
        }
        languageTag = try {
            engine.language?.toLanguageTag()
        } catch (_: Throwable) {
            null
        }
        try {
            engine.setSpeechRate(1.0f)
            engine.setPitch(1.0f)
        } catch (_: Throwable) {
        }

        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {}

            override fun onDone(utteranceId: String?) {
                releaseFocusWhenIdle()
            }

            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                releaseFocusWhenIdle()
            }

            override fun onError(utteranceId: String?, errorCode: Int) {
                releaseFocusWhenIdle()
            }

            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                releaseFocusWhenIdle()
            }
        })

        state = InitState.READY
        notifyReady(true)

        while (pending.isNotEmpty()) {
            val u = pending.removeFirst()
            speakNow(u.text, u.flush)
        }
    }

    private fun notifyReady(ok: Boolean) {
        val callbacks = readyCallbacks.toList()
        readyCallbacks.clear()
        for (cb in callbacks) {
            try {
                cb(ok)
            } catch (t: Throwable) {
                Log.w(TAG, "ready callback failed", t)
            }
        }
    }

    private fun speakNow(text: String, flush: Boolean) {
        val engine = tts
        if (state != InitState.READY || engine == null) return
        requestFocus()
        val queueMode = if (flush) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
        val utteranceId = "run3d-${++utteranceCounter}"
        try {
            val result = engine.speak(text, queueMode, null, utteranceId)
            if (result != TextToSpeech.SUCCESS) {
                Log.w(TAG, "speak() returned $result")
                releaseFocusWhenIdle()
            }
        } catch (t: Throwable) {
            Log.w(TAG, "speak failed", t)
            releaseFocusWhenIdle()
        }
    }

    private fun requestFocus() {
        val ctx = appContext ?: return
        val attrs = audioAttributes ?: return
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            val request = focusRequest ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(attrs)
                .setWillPauseWhenDucked(false)
                .setOnAudioFocusChangeListener { }
                .build()
                .also { focusRequest = it }
            am.requestAudioFocus(request)
        } catch (t: Throwable) {
            Log.w(TAG, "requestAudioFocus failed", t)
        }
    }

    private fun abandonFocus() {
        val ctx = appContext ?: return
        val request = focusRequest ?: return
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            am.abandonAudioFocusRequest(request)
        } catch (t: Throwable) {
            Log.w(TAG, "abandonAudioFocus failed", t)
        }
    }

    private fun releaseFocusWhenIdle() {
        mainHandler.removeCallbacks(releaseFocusRunnable)
        mainHandler.postDelayed(releaseFocusRunnable, RELEASE_FOCUS_DELAY_MS)
    }
}
