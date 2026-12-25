package com.run3d.run3d

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.DistanceRecord
import androidx.health.connect.client.records.ExerciseRoute
import androidx.health.connect.client.records.ExerciseRouteResult
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.SpeedRecord
import androidx.health.connect.client.records.metadata.DataOrigin
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import java.time.Duration
import java.time.Instant

/**
 * Android Health Connect에서 운동 세션·GPS 경로·심박·속도·거리 기록을 읽는 저장소.
 *
 * 모든 처리는 기기 안에서만 이루어지며 어떤 기록도 외부로 전송·저장하지 않는다.
 */
class HealthConnectRepository(private val context: Context) {

    /**
     * ExerciseRouteRequestContract로 사용자가 한 번 동의한 경로.
     * 일회성 동의라 다시 읽으면 ConsentRequired가 올 수 있어 메모리에만 잠시 보관한다.
     */
    private val consentedRoutes = mutableMapOf<String, List<ExerciseRoute.Location>>()

    companion object {
        const val HEALTH_CONNECT_PACKAGE = "com.google.android.apps.healthdata"

        /** ExerciseRoute 읽기 권한. 시스템 동의 대화상자로만 허용할 수 있어 별도로 선언한다. */
        const val PERMISSION_READ_EXERCISE_ROUTES = "android.permission.health.READ_EXERCISE_ROUTES"

        /**
         * PermissionController로 요청할 읽기 권한 집합.
         * READ_EXERCISE_ROUTES는 앱이 직접 요청해도 무시되므로 여기 넣지 않는다.
         */
        val requiredPermissions: Set<String> = setOf(
            HealthPermission.getReadPermission(ExerciseSessionRecord::class),
            HealthPermission.getReadPermission(HeartRateRecord::class),
            HealthPermission.getReadPermission(SpeedRecord::class),
            HealthPermission.getReadPermission(DistanceRecord::class),
        )

        /** 헬스 커넥트 SDK 사용 가능 여부: available / update_required / unavailable. */
        fun availability(context: Context): String {
            val status = HealthConnectClient.getSdkStatus(context, HEALTH_CONNECT_PACKAGE)
            return when (status) {
                HealthConnectClient.SDK_AVAILABLE -> "available"
                HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "update_required"
                else -> "unavailable"
            }
        }
    }

    private fun client(): HealthConnectClient = HealthConnectClient.getOrCreate(context)

    suspend fun grantedPermissions(): Set<String> = client().permissionController.getGrantedPermissions()

    /** 경로 동의 대화상자에서 받은 경로를 세션 ID에 잠시 연결해 둔다. */
    fun cacheConsentedRoute(sessionId: String, route: ExerciseRoute?) {
        if (route != null && route.route.isNotEmpty()) {
            consentedRoutes[sessionId] = route.route
        }
    }

    /** 최근 [days]일 운동 세션 목록 (최신순). 운동 종류·시각·거리·출처 앱을 포함한다. */
    suspend fun readSessions(days: Int): List<Map<String, Any?>> {
        val client = client()
        val end = Instant.now()
        val start = end.minus(Duration.ofDays(days.toLong().coerceIn(1L, 365L)))
        val response = client.readRecords(
            ReadRecordsRequest<ExerciseSessionRecord>(
                timeRangeFilter = TimeRangeFilter.between(start, end),
                ascendingOrder = false,
                pageSize = 1000,
            )
        )
        return response.records
            .sortedByDescending { it.startTime }
            .map { session -> sessionToMap(session, distanceMeters(client, session)) }
    }

    /**
     * 운동 세션 하나의 상세: GPS 경로(또는 consent_required / no_route 상태),
     * 심박 시계열, 속도 시계열, 거리.
     */
    suspend fun readSessionDetail(sessionId: String): Map<String, Any?> {
        val client = client()
        val session = client.readRecord(ExerciseSessionRecord::class, sessionId).record
        val distance = distanceMeters(client, session)
        val heartRates = readHeartRates(client, session)
        val speeds = readSpeeds(client, session)

        val routeResult = session.exerciseRouteResult
        val locations: List<ExerciseRoute.Location>? = when (routeResult) {
            is ExerciseRouteResult.Data -> routeResult.exerciseRoute.route
            else -> consentedRoutes[sessionId]
        }
        val status = when {
            locations != null && locations.size >= 2 -> "ok"
            routeResult is ExerciseRouteResult.ConsentRequired -> "consent_required"
            else -> "no_route"
        }

        val result = mutableMapOf<String, Any?>(
            "status" to status,
            "session" to sessionToMap(session, distance),
            "distanceMeters" to distance,
            "heartRates" to heartRates,
            "speeds" to speeds,
        )
        if (status == "ok" && locations != null) {
            result["route"] = locations
                .sortedBy { it.time }
                .map { location ->
                    mapOf(
                        "lat" to location.latitude,
                        "lon" to location.longitude,
                        "alt" to (location.altitude?.inMeters ?: 0.0),
                        "time" to location.time.toEpochMilli(),
                    )
                }
        }
        return result
    }

    private suspend fun distanceMeters(
        client: HealthConnectClient,
        session: ExerciseSessionRecord,
    ): Double {
        val range = TimeRangeFilter.between(session.startTime, session.endTime)
        val origin = originFilter(session)
        return try {
            val result = client.aggregate(
                AggregateRequest(
                    metrics = setOf(DistanceRecord.DISTANCE_TOTAL),
                    timeRangeFilter = range,
                    dataOriginFilter = origin,
                )
            )
            result[DistanceRecord.DISTANCE_TOTAL]?.inMeters ?: 0.0
        } catch (e: Exception) {
            // READ_DISTANCE 권한이 없거나 집계가 실패하면 개별 DistanceRecord 합으로 대체한다.
            try {
                client.readRecords(
                    ReadRecordsRequest<DistanceRecord>(
                        timeRangeFilter = range,
                        dataOriginFilter = origin,
                        pageSize = 1000,
                    )
                ).records.sumOf { it.distance.inMeters }
            } catch (e2: Exception) {
                0.0
            }
        }
    }

    private suspend fun readHeartRates(
        client: HealthConnectClient,
        session: ExerciseSessionRecord,
    ): List<Map<String, Any?>> {
        return try {
            client.readRecords(
                ReadRecordsRequest<HeartRateRecord>(
                    timeRangeFilter = TimeRangeFilter.between(session.startTime, session.endTime),
                    dataOriginFilter = originFilter(session),
                    ascendingOrder = true,
                    pageSize = 1000,
                )
            ).records
                .flatMap { it.samples }
                .sortedBy { it.time }
                .map { mapOf("time" to it.time.toEpochMilli(), "bpm" to it.beatsPerMinute) }
        } catch (e: Exception) {
            emptyList()
        }
    }

    private suspend fun readSpeeds(
        client: HealthConnectClient,
        session: ExerciseSessionRecord,
    ): List<Map<String, Any?>> {
        return try {
            client.readRecords(
                ReadRecordsRequest<SpeedRecord>(
                    timeRangeFilter = TimeRangeFilter.between(session.startTime, session.endTime),
                    dataOriginFilter = originFilter(session),
                    ascendingOrder = true,
                    pageSize = 1000,
                )
            ).records
                .flatMap { it.samples }
                .sortedBy { it.time }
                .map {
                    mapOf(
                        "time" to it.time.toEpochMilli(),
                        "metersPerSecond" to it.speed.inMetersPerSecond,
                    )
                }
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun originFilter(session: ExerciseSessionRecord): Set<DataOrigin> {
        val origin = session.metadata.dataOrigin
        return if (origin.packageName.isNotEmpty()) setOf(origin) else emptySet()
    }

    private fun sessionToMap(
        session: ExerciseSessionRecord,
        distanceMeters: Double,
    ): Map<String, Any?> {
        val packageName = session.metadata.dataOrigin.packageName
        return mapOf(
            "id" to session.metadata.id,
            "exerciseType" to session.exerciseType,
            "title" to (session.title ?: ""),
            "startTime" to session.startTime.toEpochMilli(),
            "endTime" to session.endTime.toEpochMilli(),
            "distanceMeters" to distanceMeters,
            "sourcePackage" to packageName,
            "sourceApp" to appLabel(packageName),
        )
    }

    private fun appLabel(packageName: String): String {
        if (packageName.isEmpty()) return ""
        return try {
            val pm = context.packageManager
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getApplicationInfo(packageName, PackageManager.ApplicationInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.getApplicationInfo(packageName, 0)
            }
            pm.getApplicationLabel(info).toString()
        } catch (e: Exception) {
            ""
        }
    }
}
