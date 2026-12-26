package com.run3d.run3d.wear

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material.Button
import androidx.wear.compose.material.ButtonDefaults
import androidx.wear.compose.material.Text
import kotlin.math.roundToInt

/** 원형 AMOLED 다크 팔레트. */
object WearColors {
    val background = Color(0xFF0B0F17)
    val orange = Color(0xFFFF6B2C)
    val teal = Color(0xFF2EE6C5)
    val heart = Color(0xFFFF5A6E)
    val textPrimary = Color(0xFFF5F7FA)
    val textSecondary = Color(0xFF8C96A5)
    val dark = Color(0xFF0B0F17)
    val stopBackground = Color(0xFF33141A)
}

/** 경과 시간 표기: `MM:SS` 또는 `H:MM:SS`. */
fun formatWearTime(seconds: Double): String {
    val total = seconds.roundToInt().coerceAtLeast(0)
    val h = total / 3600
    val m = (total % 3600) / 60
    val s = total % 60
    return if (h > 0) {
        "%d:%02d:%02d".format(h, m, s)
    } else {
        "%02d:%02d".format(m, s)
    }
}

/** 페이스 표기: `5'12"` (초/km). */
fun formatWearPace(secondsPerKm: Double?): String {
    if (secondsPerKm == null || secondsPerKm <= 0 || secondsPerKm.isNaN()) return "--'--\""
    val total = secondsPerKm.roundToInt()
    val m = total / 60
    val s = total % 60
    return "%d'%02d\"".format(m, s)
}

@Composable
fun SparkRunWearApp(controller: RunController) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(WearColors.background),
        contentAlignment = Alignment.Center,
    ) {
        when (controller.screen) {
            WearScreen.IDLE -> IdleScreen(controller)
            WearScreen.RUNNING, WearScreen.PAUSED -> RunScreen(controller)
            WearScreen.FINISHED -> FinishedScreen(controller)
        }
    }
}

@Composable
private fun IdleScreen(controller: RunController) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 18.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            text = "SparkRun",
            color = WearColors.orange,
            fontSize = 16.sp,
            fontWeight = FontWeight.Black,
        )
        Spacer(Modifier.height(3.dp))
        val connectionText = when (controller.phoneConnected) {
            true -> "폰 연결됨 · 실시간 동기화"
            false -> "폰 미연결 · 워치 단독 시작"
            else -> "폰 연결 확인 중..."
        }
        Text(
            text = connectionText,
            color = if (controller.phoneConnected == true) WearColors.teal else WearColors.textSecondary,
            fontSize = 10.sp,
            fontWeight = FontWeight.Medium,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(12.dp))
        Button(
            onClick = { controller.start() },
            modifier = Modifier.size(88.dp),
            shape = CircleShape,
            colors = ButtonDefaults.buttonColors(
                backgroundColor = WearColors.orange,
                contentColor = WearColors.dark,
            ),
        ) {
            Text(
                text = "START",
                fontSize = 16.sp,
                fontWeight = FontWeight.Black,
            )
        }
        Spacer(Modifier.height(10.dp))
        Text(
            text = "폰 ≡ > 갤럭시 워치 연동과 같이 쓰세요",
            color = WearColors.textSecondary,
            fontSize = 8.5.sp,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun RunScreen(controller: RunController) {
    val running = controller.screen == WearScreen.RUNNING
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 18.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            text = if (running) "● 달리는 중" else "일시정지",
            color = WearColors.orange,
            fontSize = 11.sp,
            fontWeight = FontWeight.Bold,
        )
        Spacer(Modifier.height(2.dp))
        Text(
            text = formatWearTime(controller.elapsedSeconds),
            color = WearColors.textPrimary,
            fontSize = 30.sp,
            fontWeight = FontWeight.Black,
        )
        Spacer(Modifier.height(2.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(
                text = "%.2f km".format(controller.distanceMeters / 1000.0),
                color = WearColors.textPrimary,
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold,
            )
            Text(
                text = "${formatWearPace(controller.paceSecondsPerKm)}/km",
                color = WearColors.teal,
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold,
            )
        }
        Spacer(Modifier.height(3.dp))
        Text(
            text = "♥ ${controller.heartRate?.let { "$it bpm" } ?: "-- bpm"}",
            color = WearColors.heart,
            fontSize = 11.sp,
            fontWeight = FontWeight.Bold,
        )
        Spacer(Modifier.height(10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Button(
                onClick = { if (running) controller.pause() else controller.resume() },
                modifier = Modifier.size(54.dp),
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(
                    backgroundColor = WearColors.teal,
                    contentColor = WearColors.dark,
                ),
                ) {
                Text(
                    text = if (running) "일시\n정지" else "재개",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Black,
                    textAlign = TextAlign.Center,
                    lineHeight = 11.sp,
                )
            }
            Button(
                onClick = { controller.finish() },
                modifier = Modifier.size(54.dp),
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(
                    backgroundColor = WearColors.stopBackground,
                    contentColor = WearColors.heart,
                ),
                ) {
                Text(
                    text = "종료",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Black,
                )
            }
        }
        Spacer(Modifier.height(4.dp))
        Text(
            text = if (controller.phoneSynced) "폰 GPS 동기화됨" else "폰 연결 대기",
            color = WearColors.textSecondary,
            fontSize = 8.5.sp,
        )
    }
}

@Composable
private fun FinishedScreen(controller: RunController) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            text = "수고했어요!",
            color = WearColors.orange,
            fontSize = 15.sp,
            fontWeight = FontWeight.Black,
        )
        Spacer(Modifier.height(6.dp))
        Text(
            text = "%.2f km".format(controller.distanceMeters / 1000.0),
            color = WearColors.textPrimary,
            fontSize = 26.sp,
            fontWeight = FontWeight.Black,
        )
        Spacer(Modifier.height(2.dp))
        Text(
            text = formatWearTime(controller.elapsedSeconds),
            color = WearColors.textSecondary,
            fontSize = 13.sp,
            fontWeight = FontWeight.Bold,
        )
        Spacer(Modifier.height(12.dp))
        Button(
            onClick = { controller.reset() },
            modifier = Modifier.size(70.dp),
            shape = CircleShape,
            colors = ButtonDefaults.buttonColors(
                backgroundColor = WearColors.orange,
                contentColor = WearColors.dark,
            ),
        ) {
            Text(
                text = "완료",
                fontSize = 12.sp,
                fontWeight = FontWeight.Black,
            )
        }
    }
}
