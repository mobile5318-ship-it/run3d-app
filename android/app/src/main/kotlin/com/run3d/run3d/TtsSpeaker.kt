package com.run3d.run3d

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import android.util.Log
import java.util.Locale

/**
 * 화면이 꺼져 있어도 끊기지 않도록 앱 프로세스에 붙어 사는 네이티브 TTS (v1.4.0).
 *
 * v1.3.0 실기기(삼성 안드로이드)에서 음성이 전혀 나오지 않던 문제를 막기 위해
 * 출력 경로 · 포커스 · 엔진 초기화를 모두 보강했다.
 *
 * 1. 출력 경로: `AudioAttributes.USAGE_MEDIA` + `CONTENT_TYPE_SPEECH`.
 *    (USAGE_ASSISTANCE_NAVIGATION_GUIDANCE 는 삼성 기기 / 이어폰에서 별도 볼륨 채널이나
 *    음소거된 내비게이션 채널로 빠질 수 있어 음악과 같은 미디어 채널로 통일한다.)
 *    발화 시 `KEY_PARAM_STREAM = STREAM_MUSIC`, `KEY_PARAM_VOLUME = 1.0` 를 함께 넘긴다.
 * 2. 오디오 포커스: `AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK` + `USAGE_MEDIA` 조합으로 요청해
 *    음악을 멈추지 않고 볼륨만 낮춘(덕킹) 채 그 위로 음성이 나오게 하고,
 *    발화가 끝나면(onDone / onError / onStop) 포커스를 반환한다.
 * 3. 엔진 초기화: 기본 엔진 → 직전에 성공한 엔진 → `com.google.android.tts` ·
 *    `com.samsung.SMT` → 설치된 다른 엔진 순서로 재시도한다. 초기화 타임아웃은 6초이며,
 *    타임아웃 시 다음 엔진으로 넘어간다. `ko-KR → ko → 기기 기본 로케일` 순으로 언어를
 *    폴백하고, 초기화 전/실패 상태에서 `speak` 가 오면 다시 초기화를 시작한다.
 * 4. 진단: `status()` 로 연결된 엔진 이름 · 초기화 상태 · 한국어 음성 여부 · 마지막 오류 ·
 *    미디어 볼륨 · 선택된 보이스 이름을 Flutter 로 돌려줘 `≡` 메뉴의 음성 안내 정보에 표시한다.
 *    `speak` 는 결과(`ok`, `error`, `cancelled`)를 비동기 콜백으로 돌려줘 실패를 숨기지 않는다.
 * 5. 여성 아나운서 보이스 (v1.6.0): 한국어 초기화 후 `tts.voices` 를 조회해 여성 보이스 키워드
 *    (`female` · `woman` · `여성` · `ko-kr-x-ism` · `ko-kr-x-koc` · `kr-f` · `yuna` · `seoyeon` 등)와
 *    로컬 · 고품질 여부로 점수를 매겨 가장 여성 아나운서 톤에 가까운 한국어 보이스를 고른다.
 *    보이스가 없거나 성별 구분이 안 되는 기본 보이스여도 차분하고 또렷한 여성 아나운서 톤이
 *    나오도록 피치 1.08 · 말하기 속도 0.98 을 기본 적용한다.
 *
 * 모든 공개 메서드는 메인 스레드에서 호출된다(MethodChannel 핸들러).
 */
object TtsSpeaker {
    private const val TAG = "Run3dTts"
    private const val INIT_TIMEOUT_MS = 6000L
    private const val RELEASE_FOCUS_DELAY_MS = 400L
    private const val MAX_FALLBACK_ENGINES = 3

    /** 여성 아나운서 톤 기본 피치 · 말하기 속도 (v1.6.0). */
    private const val FEMALE_PITCH = 1.08f
    private const val FEMALE_SPEECH_RATE = 0.98f

    /** 한국어 여성 보이스 이름에 흔히 들어가는 키워드. */
    private val FEMALE_VOICE_KEYWORDS = listOf(
        "female", "woman", "여성", "kr-f", "ko-kr-x-ism", "ko-kr-x-koc",
        "yuna", "seoyeon", "sora", "jiyeon", "heami", "nari", "sumi",
    )

    /** 남성으로 명시된 보이스 이름 키워드 (female 에는 male 이 포함되므로 female 여부를 먼저 본다). */
    private val MALE_VOICE_KEYWORDS = listOf("male", "man", "남성")

    enum class InitState { NONE, INITIALIZING, READY, FAILED }

    private class Utterance(
        val text: String,
        val flush: Boolean,
        val callback: ((Map<String, Any?>) -> Unit)?,
    )

    private val mainHandler = Handler(Looper.getMainLooper())

    private var appContext: Context? = null
    private var tts: TextToSpeech? = null
    private var state = InitState.NONE
    private var koreanAvailable = false
    private var languageTag: String? = null
    private var engineLabel: String? = null
    private var enginePackage: String? = null
    private var voiceName: String? = null
    private var preferredEngine: String? = null
    private var lastError: String? = null
    private var audioAttributes: AudioAttributes? = null
    private var focusRequest: AudioFocusRequest? = null
    private var initToken = 0
    private var attemptIndex = 0
    private var candidates: List<String?> = emptyList()
    private var timeoutRunnable: Runnable? = null
    private var utteranceCounter = 0

    private val activeUtterances = HashSet<String>()
    private val pending = ArrayDeque<Utterance>()
    private val readyCallbacks = mutableListOf<(Boolean) -> Unit>()

    private val releaseFocusRunnable = Runnable {
        val engine = tts
        if (state == InitState.READY &&
            activeUtterances.isEmpty() &&
            engine != null &&
            !isSpeakingSafe(engine)
        ) {
            abandonFocus()
        }
    }

    /** [text] 를 읽도록 예약한다. 초기화 전/실패 상태면 다시 초기화하고, 결과를 [callback] 으로 알려 준다. */
    fun speak(
        context: Context,
        text: String,
        flush: Boolean,
        callback: ((Map<String, Any?>) -> Unit)? = null,
    ) {
        if (text.isBlank()) {
            mainHandler.post { callback?.invoke(result(false, "읽을 문장이 비어 있어요")) }
            return
        }
        val ctx = context.applicationContext
        mainHandler.post {
            appContext = ctx
            val utterance = Utterance(text, flush, callback)
            when (state) {
                InitState.READY -> speakNow(utterance)
                InitState.INITIALIZING -> pending.addLast(utterance)
                InitState.NONE, InitState.FAILED -> {
                    pending.addLast(utterance)
                    startInit(ctx)
                }
            }
        }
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
            val leftovers = pending.toList()
            pending.clear()
            activeUtterances.clear()
            mainHandler.removeCallbacks(releaseFocusRunnable)
            try {
                tts?.stop()
            } catch (t: Throwable) {
                Log.w(TAG, "stop failed", t)
            }
            abandonFocus()
            for (u in leftovers) {
                u.callback?.invoke(result(false, "중지됨", cancelled = true))
            }
        }
    }

    /** 시작 화면 배지용 상태. 엔진 이름 · 초기화 성공 여부 · 오류 원인 · 미디어 볼륨을 담는다. */
    fun status(context: Context? = null): Map<String, Any?> {
        if (context != null && appContext == null) {
            appContext = context.applicationContext
        }
        var volume: Int? = null
        var max: Int? = null
        val ctx = appContext
        if (ctx != null) {
            try {
                val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                if (am != null) {
                    volume = am.getStreamVolume(AudioManager.STREAM_MUSIC)
                    max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                }
            } catch (t: Throwable) {
                Log.w(TAG, "read media volume failed", t)
            }
        }
        return mapOf(
            "state" to state.name,
            "ready" to (state == InitState.READY),
            "korean" to koreanAvailable,
            "language" to languageTag,
            "engine" to engineLabel,
            "enginePackage" to enginePackage,
            "lastError" to lastError,
            "mediaVolume" to volume,
            "mediaVolumeMax" to max,
            "voice" to voiceName,
        )
    }

    // ───────────────────────── 엔진 초기화 ─────────────────────────

    private fun startInit(ctx: Context) {
        initToken++
        val token = initToken
        state = InitState.INITIALIZING
        attemptIndex = 0
        lastError = null
        voiceName = null
        candidates = buildCandidates(ctx)
        Log.i(TAG, "TTS init start, candidates=${candidates.map { it ?: "device-default" }}")
        connectNext(ctx, token)
    }

    /**
     * 시도 순서: 직전에 성공한 엔진 → 기기 기본 엔진 → 설치된 엔진
     * (`com.google.android.tts`, `com.samsung.SMT` 우선, 최대 [MAX_FALLBACK_ENGINES] 개).
     * null 은 "기기 기본 엔진"을 뜻한다.
     */
    private fun buildCandidates(ctx: Context): List<String?> {
        val list = ArrayList<String?>()
        preferredEngine?.let { if (it.isNotBlank()) list.add(it) }
        list.add(null)
        val installed = try {
            val intent = Intent(TextToSpeech.Engine.INTENT_ACTION_TTS_SERVICE)
            ctx.packageManager
                .queryIntentServices(intent, 0)
                .mapNotNull { it.serviceInfo?.packageName }
                .distinct()
        } catch (t: Throwable) {
            Log.w(TAG, "TTS engine query failed", t)
            emptyList()
        }
        val preferredOrder = listOf("com.google.android.tts", "com.samsung.SMT")
        val ordered = installed.sortedBy { pkg ->
            val idx = preferredOrder.indexOf(pkg)
            if (idx >= 0) idx else preferredOrder.size
        }
        var added = 0
        for (pkg in ordered) {
            if (list.contains(pkg)) continue
            if (added >= MAX_FALLBACK_ENGINES) break
            list.add(pkg)
            added++
        }
        return list
    }

    @Suppress("DEPRECATION")
    private fun connectNext(ctx: Context, token: Int) {
        if (token != initToken || state != InitState.INITIALIZING) return
        cancelTimeout()
        shutdownEngineOnly()

        val idx = attemptIndex
        if (idx >= candidates.size) {
            failInit(lastError ?: "사용할 수 있는 TTS 엔진을 찾지 못했어요")
            return
        }
        val engineName = candidates.getOrNull(idx)
        val engineText = describeEngine(engineName)
        Log.i(TAG, "TTS init attempt ${idx + 1}/${candidates.size}: $engineText")

        val timeout = Runnable {
            if (token != initToken || state != InitState.INITIALIZING || attemptIndex != idx) {
                return@Runnable
            }
            lastError = "TTS 초기화 시간 초과 ($engineText)"
            Log.w(TAG, lastError ?: "")
            attemptIndex = idx + 1
            connectNext(ctx, token)
        }
        timeoutRunnable = timeout
        mainHandler.postDelayed(timeout, INIT_TIMEOUT_MS)

        try {
            val listener = TextToSpeech.OnInitListener { initStatus ->
                mainHandler.post {
                    if (token != initToken || state != InitState.INITIALIZING || attemptIndex != idx) {
                        // 이미 타임아웃 · 다른 엔진으로 넘어간 뒤 늦게 온 콜백은 무시한다.
                        return@post
                    }
                    cancelTimeout()
                    if (initStatus == TextToSpeech.SUCCESS) {
                        configureEngine(ctx, token, engineName)
                    } else {
                        lastError = "엔진 초기화 실패 ($engineText, code=$initStatus)"
                        Log.w(TAG, lastError ?: "")
                        attemptIndex = idx + 1
                        connectNext(ctx, token)
                    }
                }
            }
            tts = if (engineName == null) {
                TextToSpeech(ctx, listener)
            } else {
                TextToSpeech(ctx, listener, engineName)
            }
        } catch (t: Throwable) {
            Log.w(TAG, "TextToSpeech creation failed ($engineText)", t)
            lastError = "TTS 엔진을 열지 못했어요 ($engineText)"
            attemptIndex = idx + 1
            connectNext(ctx, token)
        }
    }

    /** 엔진이 초기화되면 미디어 출력 속성 · 한국어 음성 · 진행 리스너를 설정한다. */
    private fun configureEngine(ctx: Context, token: Int, requestedEngine: String?) {
        val engine = tts
        if (engine == null) {
            lastError = "TTS 엔진이 준비되지 않았어요"
            attemptIndex++
            connectNext(ctx, token)
            return
        }

        // 음악 · 블루투스 이어폰과 같은 미디어 채널로 확실히 나오게 한다.
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        audioAttributes = attrs
        try {
            engine.setAudioAttributes(attrs)
        } catch (t: Throwable) {
            Log.w(TAG, "setAudioAttributes failed", t)
        }

        // 한국어 음성 우선. 없으면 기기 기본 로케일로 폴백.
        var chosen: Locale? = null
        val wanted = listOf(
            Locale.KOREA,
            Locale.KOREAN,
            Locale.forLanguageTag("ko-KR"),
            Locale.forLanguageTag("ko"),
        ).distinctBy { it.toLanguageTag() }
        for (locale in wanted) {
            val available = try {
                engine.isLanguageAvailable(locale)
            } catch (_: Throwable) {
                TextToSpeech.LANG_NOT_SUPPORTED
            }
            if (available >= TextToSpeech.LANG_AVAILABLE) {
                val setResult = try {
                    engine.setLanguage(locale)
                } catch (_: Throwable) {
                    TextToSpeech.LANG_NOT_SUPPORTED
                }
                if (setResult >= TextToSpeech.LANG_AVAILABLE) {
                    chosen = locale
                    break
                }
            }
        }
        var usingKorean = chosen != null
        if (chosen == null) {
            val fallback = Locale.getDefault()
            try {
                val available = engine.isLanguageAvailable(fallback)
                if (available >= TextToSpeech.LANG_AVAILABLE) {
                    engine.setLanguage(fallback)
                    usingKorean = fallback.language == "ko"
                }
            } catch (_: Throwable) {
                // 기본 로케일도 실패하면 기본 음성 그대로 시도한다.
            }
        }
        koreanAvailable = usingKorean
        // v1.6.0: 한국어 여성 아나운서 보이스 우선 선택.
        val selectedVoice = selectKoreanVoice(engine)
        if (selectedVoice != null) {
            try {
                val voiceResult = engine.setVoice(selectedVoice)
                if (voiceResult == TextToSpeech.SUCCESS) {
                    voiceName = selectedVoice.name
                    Log.i(TAG, "voice selected: ${selectedVoice.name} (locale=${selectedVoice.locale?.toLanguageTag()})")
                } else {
                    voiceName = null
                    Log.w(TAG, "setVoice failed code=$voiceResult (${selectedVoice.name})")
                }
            } catch (t: Throwable) {
                voiceName = null
                Log.w(TAG, "setVoice failed (${selectedVoice.name})", t)
            }
        } else {
            voiceName = null
            Log.i(TAG, "no Korean voice found; using default voice with female tone")
        }
        languageTag = try {
            engine.language?.toLanguageTag()
        } catch (_: Throwable) {
            selectedVoice?.locale?.toLanguageTag()
        }
        // 성별 구분이 안 되는 기본 보이스여도 차분하고 또렷한 여성 아나운서 톤으로 들리게 한다.
        try {
            engine.setSpeechRate(FEMALE_SPEECH_RATE)
            engine.setPitch(FEMALE_PITCH)
        } catch (_: Throwable) {
            // 음성 속도 · 피치 설정 실패는 치명적이지 않다.
        }

        val resolvedPackage = try {
            requestedEngine ?: engine.defaultEngine
        } catch (_: Throwable) {
            requestedEngine
        }
        enginePackage = resolvedPackage
        engineLabel = resolveEngineLabel(ctx, resolvedPackage) ?: resolvedPackage ?: "기본 TTS 엔진"
        if (!resolvedPackage.isNullOrBlank()) preferredEngine = resolvedPackage

        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {
                // speakNow 에서 미리 activeUtterances 에 추가해 둔다.
            }

            override fun onDone(utteranceId: String?) {
                finishUtterance(utteranceId)
            }

            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                mainHandler.post {
                    lastError = "발화 오류"
                    finishUtteranceOnMain(utteranceId)
                }
            }

            override fun onError(utteranceId: String?, errorCode: Int) {
                mainHandler.post {
                    lastError = "발화 오류 (code=$errorCode)"
                    Log.w(TAG, "utterance error id=$utteranceId code=$errorCode")
                    finishUtteranceOnMain(utteranceId)
                }
            }

            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                finishUtterance(utteranceId)
            }
        })

        state = InitState.READY
        lastError = null
        Log.i(TAG, "TTS ready: engine=$engineLabel pkg=$enginePackage lang=$languageTag korean=$koreanAvailable voice=$voiceName")
        notifyReady(true)

        while (pending.isNotEmpty()) {
            val u = pending.removeFirst()
            speakNow(u)
        }
    }

    private fun failInit(reason: String) {
        cancelTimeout()
        lastError = reason
        state = InitState.FAILED
        shutdownEngineOnly()
        Log.w(TAG, "TTS init failed: $reason")
        val leftovers = pending.toList()
        pending.clear()
        for (u in leftovers) {
            u.callback?.invoke(result(false, reason))
        }
        notifyReady(false)
    }

    private fun cancelTimeout() {
        timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        timeoutRunnable = null
    }

    private fun shutdownEngineOnly() {
        activeUtterances.clear()
        val engine = tts
        tts = null
        if (engine != null) {
            try {
                engine.stop()
            } catch (_: Throwable) {
            }
            try {
                engine.shutdown()
            } catch (_: Throwable) {
            }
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

    // ───────────────────────── 발화 ─────────────────────────

    private fun speakNow(u: Utterance) {
        val engine = tts
        if (state != InitState.READY || engine == null) {
            u.callback?.invoke(result(false, lastError ?: "TTS가 준비되지 않았어요"))
            return
        }
        requestFocus()
        val params = Bundle().apply {
            putInt(TextToSpeech.Engine.KEY_PARAM_STREAM, AudioManager.STREAM_MUSIC)
            putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, 1.0f)
        }
        val queueMode = if (u.flush) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
        val utteranceId = "run3d-${++utteranceCounter}"
        try {
            val code = engine.speak(u.text, queueMode, params, utteranceId)
            if (code == TextToSpeech.SUCCESS) {
                if (u.flush) activeUtterances.clear()
                activeUtterances.add(utteranceId)
                lastError = null
                Log.i(TAG, "speak queued id=$utteranceId len=${u.text.length}")
                u.callback?.invoke(result(true, null))
            } else {
                lastError = "발화 요청 실패 (code=$code)"
                Log.w(TAG, lastError ?: "")
                releaseFocusWhenIdle()
                u.callback?.invoke(result(false, lastError))
            }
        } catch (t: Throwable) {
            lastError = "발화 요청 중 오류: ${t.message ?: t.javaClass.simpleName}"
            Log.w(TAG, "speak failed", t)
            releaseFocusWhenIdle()
            u.callback?.invoke(result(false, lastError))
        }
    }

    private fun finishUtterance(utteranceId: String?) {
        mainHandler.post { finishUtteranceOnMain(utteranceId) }
    }

    private fun finishUtteranceOnMain(utteranceId: String?) {
        if (utteranceId != null) activeUtterances.remove(utteranceId)
        releaseFocusWhenIdle()
    }

    /** 음악 위에 덕킹으로 안내가 나오도록 AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK 를 요청한다. */
    private fun requestFocus() {
        val ctx = appContext ?: return
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            val attrs = audioAttributes ?: AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build()
            val request = focusRequest ?: AudioFocusRequest.Builder(
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
            )
                .setAudioAttributes(attrs)
                .setWillPauseWhenDucked(false)
                .setAcceptsDelayedFocusGain(false)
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

    private fun isSpeakingSafe(engine: TextToSpeech): Boolean {
        return try {
            engine.isSpeaking
        } catch (_: Throwable) {
            false
        }
    }

    private fun resolveEngineLabel(ctx: Context, packageName: String?): String? {
        if (packageName.isNullOrBlank()) return null
        return try {
            val pm = ctx.packageManager
            val appInfo = pm.getApplicationInfo(packageName, 0)
            val label = pm.getApplicationLabel(appInfo).toString()
            if (label.isBlank() || label == packageName) packageName else label
        } catch (_: Throwable) {
            packageName
        }
    }

    private fun describeEngine(engineName: String?): String =
        engineName ?: "기기 기본 엔진"

    // ───────────────────────── 여성 아나운서 보이스 선택 (v1.6.0) ─────────────────────────

    /**
     * 한국어 보이스 중 여성 아나운서 톤에 가장 가까운 보이스를 고른다.
     *
     * 점수: 여성 키워드 +200 (남성만 있는 이름 -150), 고품질 +20, 온디바이스 +15,
     * 네트워크 전용 -5, 미설치 -30, 저지연 +5. 한국어 보이스가 없으면 null.
     */
    private fun selectKoreanVoice(engine: TextToSpeech): Voice? {
        val voices: Set<Voice> = try {
            engine.voices ?: emptySet()
        } catch (t: Throwable) {
            Log.w(TAG, "query voices failed", t)
            emptySet()
        }
        val korean = voices.filter { v ->
            val locale = v.locale
            locale != null && locale.language.equals("ko", ignoreCase = true)
        }
        if (korean.isEmpty()) return null
        return korean.sortedByDescending { scoreVoice(it) }.firstOrNull()
    }

    private fun scoreVoice(v: Voice): Int {
        val name = (v.name ?: "").lowercase(Locale.ROOT)
        var score = 0
        val hasFemale = FEMALE_VOICE_KEYWORDS.any { name.contains(it) }
        val hasMaleOnly = !hasFemale && MALE_VOICE_KEYWORDS.any { name.contains(it) }
        if (hasFemale) score += 200
        if (hasMaleOnly) score -= 150
        if (v.quality >= Voice.QUALITY_HIGH) score += 20
        else if (v.quality <= Voice.QUALITY_LOW) score -= 10
        if (v.isNetworkConnectionRequired) score -= 5 else score += 15
        val features = v.features
        if (features != null && features.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)) score -= 30
        if (v.latency <= Voice.LATENCY_LOW) score += 5
        else if (v.latency >= Voice.LATENCY_VERY_HIGH) score -= 5
        return score
    }

    private fun result(
        ok: Boolean,
        error: String?,
        cancelled: Boolean = false,
    ): Map<String, Any?> = mapOf(
        "ok" to ok,
        "error" to error,
        "cancelled" to cancelled,
    )
}
