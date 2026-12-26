package com.run3d.run3d.wear

import android.content.Context
import android.net.Uri
import com.google.android.gms.wearable.DataMap
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import org.json.JSONObject

/** 폰이 보낸 러닝 상태 (`/sparkrun/state`). */
data class WearRunStateData(
    val status: String,
    val distanceMeters: Double,
    val elapsedSeconds: Double,
    val paceSecondsPerKm: Double?,
    val heartRate: Int?,
)

/**
 * 워치 ↔ 폰 SparkRun Data Layer 메신저 (v1.9.0).
 *
 * - 워치 → 폰 : MessageClient `/sparkrun/cmd` (start · pause · resume · stop)
 *               MessageClient + DataClient `/sparkrun/hr` (심박수)
 * - 폰 → 워치 : MessageClient · DataClient `/sparkrun/state` 수신
 */
class WearMessenger(context: Context) {
    companion object {
        const val PATH_STATE = "/sparkrun/state"
        const val PATH_CMD = "/sparkrun/cmd"
        const val PATH_HR = "/sparkrun/hr"
        const val PATH_PING = "/sparkrun/ping"
    }

    private val appContext = context.applicationContext
    private val messageClient = Wearable.getMessageClient(appContext)
    private val dataClient = Wearable.getDataClient(appContext)
    private val nodeClient = Wearable.getNodeClient(appContext)

    fun hasConnectedNode(onResult: (Boolean) -> Unit) {
        nodeClient.connectedNodes
            .addOnSuccessListener { nodes -> onResult(nodes.isNotEmpty()) }
            .addOnFailureListener { onResult(false) }
    }

    /** 폰에 러닝 명령을 보낸다. */
    fun sendCommand(cmd: String) {
        val payload = JSONObject()
            .put("cmd", cmd)
            .put("ts", System.currentTimeMillis())
            .toString()
            .toByteArray(Charsets.UTF_8)
        nodeClient.connectedNodes.addOnSuccessListener { nodes ->
            for (node in nodes) {
                messageClient.sendMessage(node.id, PATH_CMD, payload)
            }
        }
    }

    /** 폰에 심박수를 보낸다 (즉시 전달용 메시지 + 최신값 DataItem). */
    fun sendHeartRate(bpm: Int) {
        val payload = JSONObject()
            .put("bpm", bpm)
            .put("ts", System.currentTimeMillis())
            .toString()
            .toByteArray(Charsets.UTF_8)
        nodeClient.connectedNodes.addOnSuccessListener { nodes ->
            for (node in nodes) {
                messageClient.sendMessage(node.id, PATH_HR, payload)
            }
        }
        val request = PutDataMapRequest.create(PATH_HR).apply {
            dataMap.putInt("bpm", bpm)
            dataMap.putLong("ts", System.currentTimeMillis())
        }
        dataClient.putDataItem(request.asPutDataRequest())
    }

    /** 폰이 마지막으로 보낸 상태(DataItem)를 읽는다. */
    fun readLatestState(onState: (WearRunStateData) -> Unit) {
        val uri = Uri.Builder().scheme("wear").path(PATH_STATE).build()
        dataClient.getDataItem(uri).addOnSuccessListener { item ->
            val bytes = item.data ?: return@addOnSuccessListener
            val map = DataMap.fromByteArray(bytes)
            parseState(map)?.let(onState)
        }
    }

    fun messageToState(bytes: ByteArray?): WearRunStateData? {
        if (bytes == null) return null
        return parseState(DataMap.fromByteArray(bytes))
    }

    fun dataMapToState(map: DataMap?): WearRunStateData? = parseState(map)

    private fun parseState(map: DataMap?): WearRunStateData? {
        if (map == null) return null
        val status = map.getString("status") ?: return null
        val pace = if (map.containsKey("paceSecondsPerKm")) {
            map.getDouble("paceSecondsPerKm")
        } else {
            null
        }
        val heart = if (map.containsKey("heartRate")) map.getInt("heartRate") else null
        return WearRunStateData(
            status = status,
            distanceMeters = map.getDouble("distanceMeters", 0.0),
            elapsedSeconds = map.getDouble("elapsedSeconds", 0.0),
            paceSecondsPerKm = pace,
            heartRate = heart,
        )
    }
}
