package com.run3d.run3d.wear

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** 워치 화면 상태. */
enum class WearScreen { IDLE, RUNNING, PAUSED, FINISHED }

/**
 * 워치 러닝 상태 관리자 (v1.9.0).
 *
 * - START → 폰에 `start` 명령을 보내고, 폰 GPS 기준 상태(거리 · 페이스 · 시간)를 받아 표시한다.
 *   폰이 없어도 워치 자체 타이머로 경과 시간은 계속 흐른다.
 * - 일시정지 / 재개 / 종료 버튼은 각각 `pause` · `resume` · `stop` 명령을 폰에 보낸다.
 * - 심박 센서 값을 화면에 보여 주고, 러닝 중에는 2초마다 폰으로 보낸다.
 */
class RunController(context: Context) {
    val messenger = WearMessenger(context)

    var screen by mutableStateOf(WearScreen.IDLE)
        private set
    var elapsedSeconds by mutableStateOf(0.0)
        private set
    var distanceMeters by mutableStateOf(0.0)
        private set
    var paceSecondsPerKm by mutableStateOf<Double?>(null)
        private set
    var heartRate by mutableStateOf<Int?>(null)
        private set

    /** null = 확인 중, true = 폰 연결됨, false = 폰 미연결. */
    var phoneConnected by mutableStateOf<Boolean?>(null)
        private set
    var phoneSynced by mutableStateOf(false)
        private set

    private var startedAtMs: Long? = null
    private var accumulatedMs: Long = 0L
    private var tickerJob: Job? = null
    private var lastHeartRateSentAt = 0L
    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())

    fun checkConnection() {
        messenger.hasConnectedNode { connected -> phoneConnected = connected }
    }

    fun start() {
        if (screen == WearScreen.RUNNING) return
        screen = WearScreen.RUNNING
        accumulatedMs = 0L
        startedAtMs = System.currentTimeMillis()
        elapsedSeconds = 0.0
        distanceMeters = 0.0
        paceSecondsPerKm = null
        messenger.sendCommand("start")
        startTicker()
    }

    fun pause() {
        if (screen != WearScreen.RUNNING) return
        accumulate()
        screen = WearScreen.PAUSED
        stopTicker()
        messenger.sendCommand("pause")
    }

    fun resume() {
        if (screen != WearScreen.PAUSED) return
        startedAtMs = System.currentTimeMillis()
        screen = WearScreen.RUNNING
        messenger.sendCommand("resume")
        startTicker()
    }

    fun finish() {
        if (screen != WearScreen.RUNNING && screen != WearScreen.PAUSED) return
        if (screen == WearScreen.RUNNING) accumulate()
        screen = WearScreen.FINISHED
        stopTicker()
        messenger.sendCommand("stop")
    }

    fun reset() {
        stopTicker()
        screen = WearScreen.IDLE
        elapsedSeconds = 0.0
        distanceMeters = 0.0
        paceSecondsPerKm = null
        phoneSynced = false
        startedAtMs = null
        accumulatedMs = 0L
    }

    fun onHeartRate(bpm: Int) {
        heartRate = bpm
        val now = System.currentTimeMillis()
        if (screen == WearScreen.RUNNING && now - lastHeartRateSentAt >= 2000L) {
            lastHeartRateSentAt = now
            messenger.sendHeartRate(bpm)
        }
    }

    /** 폰이 보낸 상태(`/sparkrun/state`)를 화면에 반영한다. */
    fun onPhoneState(state: WearRunStateData) {
        phoneSynced = true
        phoneConnected = true
        when (state.status) {
            "running", "paused" -> {
                distanceMeters = state.distanceMeters
                paceSecondsPerKm = state.paceSecondsPerKm
                when {
                    screen == WearScreen.IDLE -> {
                        screen = if (state.status == "paused") WearScreen.PAUSED else WearScreen.RUNNING
                        if (screen == WearScreen.RUNNING) {
                            accumulatedMs = (state.elapsedSeconds * 1000).toLong()
                            startedAtMs = System.currentTimeMillis()
                            startTicker()
                        } else {
                            accumulatedMs = (state.elapsedSeconds * 1000).toLong()
                            elapsedSeconds = state.elapsedSeconds
                        }
                    }
                    screen == WearScreen.RUNNING && state.status == "paused" -> {
                        accumulate()
                        screen = WearScreen.PAUSED
                        stopTicker()
                    }
                    screen == WearScreen.PAUSED && state.status == "running" -> {
                        startedAtMs = System.currentTimeMillis()
                        screen = WearScreen.RUNNING
                        startTicker()
                    }
                }
                if (heartRate == null) heartRate = state.heartRate
            }
            "idle" -> {
                // 폰에서 저장·종료되면 대기 화면으로 돌아간다. (워치 완료 화면은 유지)
                if (screen != WearScreen.IDLE && screen != WearScreen.FINISHED) {
                    reset()
                }
            }
        }
    }

    private fun accumulate() {
        val started = startedAtMs ?: return
        accumulatedMs += (System.currentTimeMillis() - started).coerceAtLeast(0L)
        startedAtMs = null
    }

    private fun startTicker() {
        stopTicker()
        tickerJob = scope.launch {
            while (true) {
                val started = startedAtMs
                val ms = accumulatedMs +
                    if (started != null) (System.currentTimeMillis() - started).coerceAtLeast(0L) else 0L
                elapsedSeconds = ms / 1000.0
                delay(200)
            }
        }
    }

    private fun stopTicker() {
        tickerJob?.cancel()
        tickerJob = null
    }

    fun dispose() {
        stopTicker()
    }
}
