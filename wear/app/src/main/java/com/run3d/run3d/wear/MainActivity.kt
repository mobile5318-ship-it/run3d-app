package com.run3d.run3d.wear

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import com.google.android.gms.wearable.DataClient
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.MessageClient
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.Wearable

/**
 * SparkRun 갤럭시 워치(Wear OS) 앱 메인 화면 (v1.9.0).
 *
 * Jetpack Compose for Wear OS 원형 AMOLED 다크 UI (#0B0F17 · #FF6B2C 오렌지).
 * 폰 SparkRun 과 Data Layer(`/sparkrun/state` · `/sparkrun/cmd` · `/sparkrun/hr`)로
 * 양방향 통신한다.
 */
class MainActivity : ComponentActivity(),
    MessageClient.OnMessageReceivedListener,
    DataClient.OnDataChangedListener {

    private lateinit var controller: RunController
    private lateinit var heartRate: HeartRateMonitor

    private val permissionLauncher =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            if (granted) heartRate.start()
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        controller = RunController(applicationContext)
        heartRate = HeartRateMonitor(applicationContext) { bpm -> controller.onHeartRate(bpm) }
        setContent { SparkRunWearApp(controller) }

        if (ContextCompat.checkSelfPermission(this, Manifest.permission.BODY_SENSORS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            heartRate.start()
        } else {
            permissionLauncher.launch(Manifest.permission.BODY_SENSORS)
        }
    }

    override fun onResume() {
        super.onResume()
        Wearable.getMessageClient(this).addListener(this)
        Wearable.getDataClient(this).addListener(this)
        controller.checkConnection()
        controller.messenger.readLatestState { controller.onPhoneState(it) }
    }

    override fun onPause() {
        Wearable.getMessageClient(this).removeListener(this)
        Wearable.getDataClient(this).removeListener(this)
        super.onPause()
    }

    override fun onDestroy() {
        heartRate.stop()
        controller.dispose()
        super.onDestroy()
    }

    override fun onMessageReceived(messageEvent: MessageEvent) {
        when (messageEvent.path) {
            WearMessenger.PATH_STATE -> {
                controller.messenger.messageToState(messageEvent.data)?.let {
                    controller.onPhoneState(it)
                }
            }
            WearMessenger.PATH_PING -> controller.checkConnection()
        }
    }

    override fun onDataChanged(dataEvents: DataEventBuffer) {
        for (event in dataEvents) {
            if (event.type != DataEvent.TYPE_CHANGED) continue
            if (event.dataItem.uri.path != WearMessenger.PATH_STATE) continue
            val bytes = event.dataItem.data ?: continue
            val map = com.google.android.gms.wearable.DataMap.fromByteArray(bytes)
            controller.messenger.dataMapToState(map)?.let { controller.onPhoneState(it) }
        }
    }
}
