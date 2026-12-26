package com.run3d.run3d.wear

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager

/**
 * 워치 심박 센서(TYPE_HEART_RATE) 측정기 (v1.9.0).
 * BODY_SENSORS 권한이 허용된 뒤 [start] 를 부른다. 센서가 없으면 조용히 넘어간다.
 */
class HeartRateMonitor(context: Context, private val onBpm: (Int) -> Unit) :
    SensorEventListener {

    private val sensorManager =
        context.applicationContext.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val sensor: Sensor? = sensorManager.getDefaultSensor(Sensor.TYPE_HEART_RATE)
    private var listening = false

    val available: Boolean get() = sensor != null

    fun start() {
        if (listening) return
        val target = sensor ?: return
        listening = sensorManager.registerListener(this, target, SensorManager.SENSOR_DELAY_NORMAL)
    }

    fun stop() {
        if (!listening) return
        sensorManager.unregisterListener(this)
        listening = false
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type != Sensor.TYPE_HEART_RATE) return
        val bpm = event.values.firstOrNull()?.toInt() ?: return
        if (bpm in 30..250) onBpm(bpm)
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        // 정확도 변화는 무시한다.
    }
}
