package com.run3d.run3d

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.result.ActivityResultLauncher
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.contracts.ExerciseRouteRequestContract
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * Run3D 메인 화면.
 *
 * ActivityResultContract(권한 요청·운동 경로 동의)를 쓰기 위해 FlutterFragmentActivity를 상속한다.
 * 헬스 커넥트 연동은 MethodChannel(`com.run3d.run3d/health_connect`)로 Flutter와 통신한다.
 */
class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val CHANNEL = "com.run3d.run3d/health_connect"
        private const val TTS_CHANNEL = "com.run3d.run3d/tts"
        private const val ACTION_SHOW_PERMISSIONS_RATIONALE =
            "androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"
        private const val ACTION_VIEW_PERMISSION_USAGE =
            "android.intent.action.VIEW_PERMISSION_USAGE"
        private const val CATEGORY_HEALTH_PERMISSIONS =
            "android.intent.category.HEALTH_PERMISSIONS"
    }

    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private lateinit var repository: HealthConnectRepository
    private lateinit var permissionLauncher: ActivityResultLauncher<Set<String>>
    private lateinit var routeLauncher: ActivityResultLauncher<String>
    private var channel: MethodChannel? = null
    private var ttsChannel: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingRouteResult: MethodChannel.Result? = null
    private var pendingRationale = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        repository = HealthConnectRepository(applicationContext)
        handleRationaleIntent(intent)

        permissionLauncher = registerForActivityResult(
            PermissionController.createRequestPermissionResultContract()
        ) { granted ->
            val result = pendingPermissionResult
            pendingPermissionResult = null
            // 결과 대화상자의 반환값만 믿지 않고 실제 허용 상태를 다시 확인한다.
            // (Android 14+ 시스템 권한 화면은 이번에 새로 허용된 값만 돌려줄 수 있다.)
            scope.launch {
                val current = try {
                    repository.grantedPermissions()
                } catch (_: Exception) {
                    granted
                }
                result?.success(HealthConnectRepository.hasRequiredPermissions(current))
            }
        }

        routeLauncher = registerForActivityResult(ExerciseRouteRequestContract()) { route ->
            val result = pendingRouteResult
            pendingRouteResult = null
            // 대화상자에서 동의하면 경로를 받고, 거절하면 null이 온다.
            result?.success(route != null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = methodChannel
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkAvailability" -> result.success(HealthConnectRepository.availability(this))

                "consumeRationaleRequest" -> {
                    val pending = pendingRationale
                    pendingRationale = false
                    result.success(pending)
                }

                // 이미 허용한 권한을 매번 다시 요청하지 않도록, 현재 허용 상태를 먼저 돌려준다.
                "checkPermissions" -> {
                    scope.launch {
                        try {
                            val granted = repository.grantedPermissions()
                            result.success(
                                mapOf(
                                    "granted" to granted.toList(),
                                    "missingRequired" to
                                        (HealthConnectRepository.requiredPermissions - granted).toList(),
                                    "missingRequestable" to
                                        (HealthConnectRepository.requestablePermissions - granted).toList(),
                                )
                            )
                        } catch (e: Exception) {
                            result.error(
                                "HEALTH_CONNECT_ERROR",
                                e.message ?: "헬스 커넥트 권한 상태를 확인하지 못했습니다.",
                                null,
                            )
                        }
                    }
                }

                "requestPermissions" -> requestPermissions(result)

                "getSessions" -> {
                    val days = call.argument<Int>("days") ?: 30
                    scope.launch {
                        try {
                            result.success(repository.readSessions(days))
                        } catch (e: SecurityException) {
                            result.error(
                                "PERMISSION_DENIED",
                                "헬스 커넥트 권한이 필요합니다. 권한을 허용한 뒤 다시 시도해 주세요.",
                                null,
                            )
                        } catch (e: Exception) {
                            result.error(
                                "HEALTH_CONNECT_ERROR",
                                e.message ?: "헬스 커넥트 운동 기록을 읽지 못했습니다.",
                                null,
                            )
                        }
                    }
                }

                "getSessionDetail" -> {
                    val id = call.argument<String>("id")
                    if (id.isNullOrEmpty()) {
                        result.error("INVALID_ARGUMENT", "운동 세션 ID가 없습니다.", null)
                    } else {
                        scope.launch {
                            try {
                                result.success(repository.readSessionDetail(id))
                            } catch (e: SecurityException) {
                                result.error(
                                    "PERMISSION_DENIED",
                                    "헬스 커넥트 권한이 필요합니다. 권한을 허용한 뒤 다시 시도해 주세요.",
                                    null,
                                )
                            } catch (e: Exception) {
                                result.error(
                                    "HEALTH_CONNECT_ERROR",
                                    e.message ?: "운동 기록을 불러오지 못했습니다.",
                                    null,
                                )
                            }
                        }
                    }
                }

                "requestRouteConsent" -> requestRouteConsent(call.argument<String>("id"), result)

                "openPlayStore" -> {
                    openPlayStore()
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }

        // 실시간 러닝 음성 안내(TTS): 화면이 꺼져도 발화하는 네이티브 TtsSpeaker 와 연결한다.
        // v1.4.0: speak 가 실제 발화 결과(ok · error · cancelled)를 비동기로 돌려주고,
        //         status 가 연결된 엔진 이름 · 초기화 성공 여부 · 오류 원인 · 미디어 볼륨을 담는다.
        val voiceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TTS_CHANNEL)
        ttsChannel = voiceChannel
        voiceChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    val flush = call.argument<Boolean>("flush") ?: false
                    TtsSpeaker.speak(applicationContext, text, flush) { payload ->
                        result.success(payload)
                    }
                }

                "stop" -> {
                    TtsSpeaker.stop()
                    result.success(null)
                }

                "ensureReady" -> TtsSpeaker.ensureReady(applicationContext) {
                    result.success(TtsSpeaker.status(applicationContext))
                }

                "status" -> result.success(TtsSpeaker.status(applicationContext))

                else -> result.notImplemented()
            }
        }

        // v1.9.0: 갤럭시 워치(Wear OS) 컴패니언 연동 — MethodChannel `com.run3d.run3d/wear`.
        WearSyncBridge.attach(flutterEngine, applicationContext)
    }

    private fun requestPermissions(result: MethodChannel.Result) {
        if (pendingPermissionResult != null) {
            result.error("BUSY", "권한 요청이 이미 진행 중입니다.", null)
            return
        }
        scope.launch {
            try {
                val granted = repository.grantedPermissions()
                // 핵심 권한이 이미 허용되어 있으면 선택 권한이 빠져 있어도 다시 묻지 않는다.
                if (HealthConnectRepository.hasRequiredPermissions(granted)) {
                    result.success(true)
                    return@launch
                }
                val missing = HealthConnectRepository.requestablePermissions - granted
                if (missing.isEmpty()) {
                    result.success(true)
                    return@launch
                }
                pendingPermissionResult = result
                permissionLauncher.launch(missing)
            } catch (e: Exception) {
                result.error(
                    "HEALTH_CONNECT_ERROR",
                    e.message ?: "헬스 커넥트 권한 상태를 확인하지 못했습니다.",
                    null,
                )
            }
        }
    }

    private fun requestRouteConsent(sessionId: String?, result: MethodChannel.Result) {
        if (sessionId.isNullOrEmpty()) {
            result.error("INVALID_ARGUMENT", "운동 세션 ID가 없습니다.", null)
            return
        }
        if (pendingRouteResult != null) {
            result.error("BUSY", "경로 동의 요청이 이미 진행 중입니다.", null)
            return
        }
        pendingRouteResult = result
        routeLauncher.launch(sessionId)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (isRationaleIntent(intent)) {
            pendingRationale = true
            channel?.invokeMethod("showRationale", null)
        }
    }

    private fun handleRationaleIntent(intent: Intent?) {
        if (isRationaleIntent(intent)) {
            pendingRationale = true
        }
    }

    private fun isRationaleIntent(intent: Intent?): Boolean {
        if (intent == null) return false
        val action = intent.action ?: return false
        return action == ACTION_SHOW_PERMISSIONS_RATIONALE ||
            (action == ACTION_VIEW_PERMISSION_USAGE && intent.hasCategory(CATEGORY_HEALTH_PERMISSIONS))
    }

    private fun openPlayStore() {
        val packageName = HealthConnectRepository.HEALTH_CONNECT_PACKAGE
        val market = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName"))
        try {
            startActivity(market)
        } catch (e: Exception) {
            try {
                startActivity(
                    Intent(
                        Intent.ACTION_VIEW,
                        Uri.parse("https://play.google.com/store/apps/details?id=$packageName"),
                    )
                )
            } catch (_: Exception) {
                // 스토어를 열 수 없는 기기에서는 아무것도 하지 않는다.
            }
        }
    }

    override fun onDestroy() {
        scope.cancel()
        channel?.setMethodCallHandler(null)
        channel = null
        ttsChannel?.setMethodCallHandler(null)
        ttsChannel = null
        // TtsSpeaker 는 applicationContext 기반 싱글턴이라 Activity 가 사라져도 유지한다.
        super.onDestroy()
    }
}
