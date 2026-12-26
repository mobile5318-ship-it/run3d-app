package com.run3d.run3d

import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMap
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.WearableListenerService
import org.json.JSONObject

/**
 * 워치 앱이 보낸 메시지·데이터를 받아 Flutter 로 넘기는 WearableListenerService (v1.9.0).
 *
 * - `/sparkrun/cmd` : `{"cmd":"start"|"pause"|"resume"|"stop"}` (또는 `cmd=pause`)
 * - `/sparkrun/hr`  : `{"bpm":142}` (또는 `bpm=142`) — MessageClient · DataClient 둘 다 지원
 *
 * AndroidManifest.xml 에 `com.google.android.gms.wearable.BIND_LISTENER` /
 * `MESSAGE_RECEIVED` / `DATA_CHANGED` 인텐트 필터로 등록한다.
 */
class SparkRunWearListenerService : WearableListenerService() {

    override fun onMessageReceived(messageEvent: MessageEvent) {
        val text = String(messageEvent.data ?: ByteArray(0), Charsets.UTF_8)
        when (messageEvent.path) {
            WearSyncBridge.PATH_CMD -> {
                val cmd = parseCommand(text)
                if (cmd.isNotEmpty()) {
                    WearSyncBridge.dispatchEvent("onWatchCommand", mapOf("cmd" to cmd))
                }
            }
            WearSyncBridge.PATH_HR -> {
                val bpm = parseHeartRate(text)
                if (bpm != null) {
                    WearSyncBridge.dispatchEvent("onWatchHeartRate", mapOf("bpm" to bpm))
                }
            }
        }
    }

    override fun onDataChanged(dataEvents: DataEventBuffer) {
        for (event in dataEvents) {
            if (event.type != DataEvent.TYPE_CHANGED) continue
            val item = event.dataItem
            if (item.uri.path != WearSyncBridge.PATH_HR) continue
            val bytes = item.data ?: continue
            val dataMap = DataMap.fromByteArray(bytes) ?: continue
            val bpm = dataMap.getInt("bpm", -1)
            if (bpm in 30..250) {
                WearSyncBridge.dispatchEvent("onWatchHeartRate", mapOf("bpm" to bpm))
            }
        }
    }

    companion object {
        /** 워치 메시지 본문에서 start/pause/resume/stop 만 뽑아낸다. */
        fun parseCommand(text: String): String {
            val trimmed = text.trim()
            if (trimmed.isEmpty()) return ""
            val raw = try {
                val json = JSONObject(trimmed)
                val value = json.optString("cmd").ifEmpty { json.optString("command") }
                value.ifEmpty { trimmed }
            } catch (_: Exception) {
                trimmed.removePrefix("cmd=")
            }.trim().lowercase()
            return when (raw) {
                "start", "pause", "resume", "stop" -> raw
                "continue" -> "resume"
                else -> ""
            }
        }

        /** 워치 메시지 본문에서 심박수(30~250 bpm)를 뽑아낸다. */
        fun parseHeartRate(text: String): Int? {
            val trimmed = text.trim()
            if (trimmed.isEmpty()) return null
            val value = try {
                JSONObject(trimmed).optInt("bpm", -1)
            } catch (_: Exception) {
                trimmed.removePrefix("bpm=").toIntOrNull() ?: -1
            }
            return if (value in 30..250) value else null
        }
    }
}
