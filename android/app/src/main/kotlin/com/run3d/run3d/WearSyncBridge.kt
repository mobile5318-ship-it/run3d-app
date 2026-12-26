package com.run3d.run3d

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.google.android.gms.wearable.DataMap
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * SparkRun 폰 앱 ↔ 갤럭시 워치(Wear OS) 컴패니언 앱 통신 브리지 (v1.9.0).
 *
 * MethodChannel `com.run3d.run3d/wear`
 *  - getConnectedWatch : 폰에 연결된 워치 노드 목록 (id · displayName · nearby)
 *  - sendRunState      : 러닝 상태(status · distanceMeters · elapsedSeconds · paceSecondsPerKm · heartRate)를
 *                        DataClient(`/sparkrun/state`) + MessageClient(`/sparkrun/state`) 로 워치에 보낸다.
 *  - requestPing       : 워치 앱에 `/sparkrun/ping` 메시지를 보낸다.
 *
 * 워치 → 폰 (`SparkRunWearListenerService` 가 받아서 전달)
 *  - `/sparkrun/cmd` (start/pause/resume/stop) → Flutter `onWatchCommand`
 *  - `/sparkrun/hr`  (심박수)                   → Flutter `onWatchHeartRate`
 */
object WearSyncBridge {
    const val CHANNEL = "com.run3d.run3d/wear"
    const val PATH_STATE = "/sparkrun/state"
    const val PATH_CMD = "/sparkrun/cmd"
    const val PATH_HR = "/sparkrun/hr"
    const val PATH_PING = "/sparkrun/ping"

    private val mainHandler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var appContext: Context? = null

    /** Flutter 엔진이 붙기 전에 워치에서 온 이벤트를 잠시 쌓아 둔다. */
    private val pendingEvents = mutableListOf<Pair<String, Map<String, Any?>>>()

    fun attach(flutterEngine: FlutterEngine, context: Context) {
        appContext = context.applicationContext
        val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = methodChannel
        methodChannel.setMethodCallHandler { call, result ->
            val ctx = appContext
            if (ctx == null) {
                result.error("NO_CONTEXT", "앱 컨텍스트가 없습니다.", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "getConnectedWatch" -> getConnectedWatch(ctx, result)
                "sendRunState" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
                    sendRunState(ctx, args, result)
                }
                "requestPing" -> requestPing(ctx, result)
                else -> result.notImplemented()
            }
        }
        // 앱이 꺼져 있는 동안 받은 워치 이벤트 전달.
        mainHandler.post {
            val queued = pendingEvents.toList()
            pendingEvents.clear()
            queued.forEach { (method, args) -> methodChannel.invokeMethod(method, args) }
        }
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    /** 리스너 서비스(백그라운드 스레드일 수 있음)에서 Flutter 로 이벤트를 보낸다. */
    fun dispatchEvent(method: String, args: Map<String, Any?>) {
        mainHandler.post {
            val ch = channel
            if (ch == null) {
                pendingEvents.add(method to args)
                if (pendingEvents.size > 32) pendingEvents.removeAt(0)
            } else {
                ch.invokeMethod(method, args)
            }
        }
    }

    private fun getConnectedWatch(context: Context, result: MethodChannel.Result) {
        Wearable.getNodeClient(context).connectedNodes
            .addOnSuccessListener { nodes ->
                result.success(
                    nodes.map { node ->
                        mapOf(
                            "id" to node.id,
                            "displayName" to (node.displayName?.takeIf { it.isNotBlank() } ?: "Galaxy Watch"),
                            "nearby" to node.isNearby,
                        )
                    }
                )
            }
            .addOnFailureListener { e ->
                result.error(
                    "WEAR_ERROR",
                    e.message ?: "워치 연결 상태를 확인하지 못했습니다.",
                    null,
                )
            }
    }

    private fun toDataMap(args: Map<*, *>): DataMap {
        val dataMap = DataMap()
        for ((key, value) in args) {
            val k = key?.toString() ?: continue
            when (value) {
                is Boolean -> dataMap.putBoolean(k, value)
                is Int -> dataMap.putInt(k, value)
                is Long -> dataMap.putLong(k, value)
                is Double -> dataMap.putDouble(k, value)
                is Float -> dataMap.putFloat(k, value)
                is String -> dataMap.putString(k, value)
                else -> if (value != null) dataMap.putString(k, value.toString())
            }
        }
        // 같은 내용이어도 데이터 변경 이벤트가 발생하도록 타임스탬프를 함께 넣는다.
        dataMap.putLong("sentAt", System.currentTimeMillis())
        return dataMap
    }

    private fun sendRunState(context: Context, args: Map<*, *>, result: MethodChannel.Result) {
        val dataMap = toDataMap(args)
        val putRequest = PutDataMapRequest.create(PATH_STATE)
        putRequest.dataMap.putAll(dataMap)
        val dataClient = Wearable.getDataClient(context)
        dataClient.putDataItem(putRequest.asPutDataRequest().setUrgent())
            .addOnCompleteListener {
                Wearable.getNodeClient(context).connectedNodes
                    .addOnSuccessListener { nodes ->
                        if (nodes.isEmpty()) {
                            result.success(0)
                            return@addOnSuccessListener
                        }
                        val payload = dataMap.toByteArray()
                        val messageClient = Wearable.getMessageClient(context)
                        var remaining = nodes.size
                        var delivered = 0
                        for (node in nodes) {
                            messageClient.sendMessage(node.id, PATH_STATE, payload)
                                .addOnCompleteListener { msg ->
                                    if (msg.isSuccessful) delivered++
                                    remaining--
                                    if (remaining == 0) result.success(delivered)
                                }
                        }
                    }
                    .addOnFailureListener { result.success(0) }
            }
    }

    private fun requestPing(context: Context, result: MethodChannel.Result) {
        Wearable.getNodeClient(context).connectedNodes
            .addOnSuccessListener { nodes ->
                if (nodes.isEmpty()) {
                    result.success(0)
                    return@addOnSuccessListener
                }
                val messageClient = Wearable.getMessageClient(context)
                val payload = "ping".toByteArray(Charsets.UTF_8)
                var remaining = nodes.size
                var delivered = 0
                for (node in nodes) {
                    messageClient.sendMessage(node.id, PATH_PING, payload)
                        .addOnCompleteListener { msg ->
                            if (msg.isSuccessful) delivered++
                            remaining--
                            if (remaining == 0) result.success(delivered)
                        }
                }
            }
            .addOnFailureListener { result.success(0) }
    }
}
