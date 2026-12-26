import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/run_record.dart';
import 'activity_stats.dart';
import 'run_history_repository.dart';

/// Firebase Realtime Database 공개 경로 (v1.9.0 '함께 달리기' 목표 공유).
///
/// `seungyong-studio` Firebase 의 Realtime DB 에서 루트는 잠겨 있고
/// `sparkrun_rooms/$room` 아래만 읽기·쓰기가 열려 있다.
/// 방 하나가 `/sparkrun_rooms/{roomCode}` 노드이며, 멤버는
/// `/sparkrun_rooms/{roomCode}/members/{memberId}` 에 저장한다.
const String goalShareDatabaseUrl =
    'https://seungyong-studio-default-rtdb.firebaseio.com/sparkrun_rooms';

/// 6자리 방 코드(`RUN-XXXX`) 생성 · 정규화 도우미.
class GoalShareCode {
  GoalShareCode._();

  static const String prefix = 'RUN-';

  /// 헷갈리는 I · O · 0 · 1 을 뺀 32글자 알파벳.
  static const String alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static const int suffixLength = 4;

  /// `RUN-` + 알파벳 4글자 (기본 32^4 ≈ 105만 가지).
  static String generate([Random? random]) {
    final rng = random ?? Random.secure();
    final buffer = StringBuffer(prefix);
    for (var i = 0; i < suffixLength; i++) {
      buffer.write(alphabet[rng.nextInt(alphabet.length)]);
    }
    return buffer.toString();
  }

  /// 사용자가 입력한 코드를 `RUN-XXXX` 형식으로 맞춘다.
  /// `run-ab12`, `AB12`, `RUN AB12`, `runab12` 모두 `RUN-AB12` 로 바뀐다.
  /// (생성할 때는 헷갈리는 문자를 빼지만, 입력은 영문 대문자 · 숫자 4자리면 받아 준다)
  /// 형식이 맞지 않으면 null.
  static String? normalize(String input) {
    var text = input.toUpperCase().replaceAll(RegExp(r'[\s\-_]'), '');
    if (text.startsWith('RUN')) text = text.substring(3);
    if (text.length != suffixLength) return null;
    if (!RegExp(r'^[A-Z0-9]{4}$').hasMatch(text)) return null;
    return '$prefix$text';
  }

  static bool isValid(String code) => normalize(code) == code;
}

/// 내 러닝 기록에서 계산한 이번 주 · 이번 달 통계.
class GoalShareStats {
  final double weeklyKm;
  final double monthlyKm;
  final int weeklyRunCount;
  final int monthlyRunCount;

  /// 가장 최근 완주 시각 (전체 기록 기준).
  final DateTime? lastRunAt;

  /// 가장 최근 완주 거리(km).
  final double? lastRunKm;

  const GoalShareStats({
    required this.weeklyKm,
    required this.monthlyKm,
    required this.weeklyRunCount,
    required this.monthlyRunCount,
    this.lastRunAt,
    this.lastRunKm,
  });

  static const GoalShareStats empty = GoalShareStats(
    weeklyKm: 0,
    monthlyKm: 0,
    weeklyRunCount: 0,
    monthlyRunCount: 0,
  );

  /// [records] 중 이번 주(월요일 시작) · 이번 달([now] 기준)에 달린 거리와 횟수를 합산한다.
  static GoalShareStats fromRecords(
    List<RunRecord> records, {
    required DateTime now,
  }) {
    final weekStart = ActivityStatsCalculator.startOfWeek(now);
    final weekEnd = weekStart.add(const Duration(days: 7));
    final monthStart = ActivityStatsCalculator.startOfMonth(now);
    final monthEnd = DateTime(now.year, now.month + 1, 1);

    var weeklyMeters = 0.0;
    var monthlyMeters = 0.0;
    var weeklyCount = 0;
    var monthlyCount = 0;
    DateTime? lastAt;
    double? lastKm;

    for (final r in records) {
      final t = r.activityTime;
      if (!t.isBefore(weekStart) && t.isBefore(weekEnd)) {
        weeklyMeters += r.distanceMeters;
        weeklyCount++;
      }
      if (!t.isBefore(monthStart) && t.isBefore(monthEnd)) {
        monthlyMeters += r.distanceMeters;
        monthlyCount++;
      }
      if (lastAt == null || t.isAfter(lastAt)) {
        lastAt = t;
        lastKm = r.distanceKm;
      }
    }

    return GoalShareStats(
      weeklyKm: weeklyMeters / 1000.0,
      monthlyKm: monthlyMeters / 1000.0,
      weeklyRunCount: weeklyCount,
      monthlyRunCount: monthlyCount,
      lastRunAt: lastAt,
      lastRunKm: lastKm,
    );
  }
}

/// 목표 공유 방에 참여한 한 사람의 현황.
class GoalShareMember {
  final String memberId;
  final String nickname;
  final double weeklyGoalKm;
  final double monthlyGoalKm;
  final double weeklyKm;
  final double monthlyKm;
  final int weeklyRunCount;
  final int monthlyRunCount;
  final DateTime? lastRunAt;
  final double? lastRunKm;
  final int cheerCount;
  final DateTime? updatedAt;

  const GoalShareMember({
    required this.memberId,
    required this.nickname,
    required this.weeklyGoalKm,
    required this.monthlyGoalKm,
    this.weeklyKm = 0,
    this.monthlyKm = 0,
    this.weeklyRunCount = 0,
    this.monthlyRunCount = 0,
    this.lastRunAt,
    this.lastRunKm,
    this.cheerCount = 0,
    this.updatedAt,
  });

  /// 주간 달성률 (0 이상, 100 초과 가능).
  double get weeklyPercent =>
      weeklyGoalKm <= 0 ? 0 : weeklyKm / weeklyGoalKm * 100.0;

  /// 월간 달성률 (0 이상, 100 초과 가능).
  double get monthlyPercent =>
      monthlyGoalKm <= 0 ? 0 : monthlyKm / monthlyGoalKm * 100.0;

  /// 프로그레스 바에 쓰는 0~1 값.
  double get weeklyProgress => (weeklyPercent / 100.0).clamp(0.0, 1.0);

  double get monthlyProgress => (monthlyPercent / 100.0).clamp(0.0, 1.0);

  bool get weeklyGoalDone => weeklyGoalKm > 0 && weeklyKm >= weeklyGoalKm;

  bool get monthlyGoalDone => monthlyGoalKm > 0 && monthlyKm >= monthlyGoalKm;

  factory GoalShareMember.fromJson(String memberId, Map<String, dynamic> json) {
    final nicknameRaw = json['nickname'];
    final nickname = nicknameRaw is String && nicknameRaw.trim().isNotEmpty
        ? nicknameRaw.trim()
        : '러너';
    return GoalShareMember(
      memberId: memberId,
      nickname: nickname,
      weeklyGoalKm: _asDouble(json['weeklyGoalKm']) ?? 20.0,
      monthlyGoalKm: _asDouble(json['monthlyGoalKm']) ?? 80.0,
      weeklyKm: _asDouble(json['weeklyKm']) ?? 0.0,
      monthlyKm: _asDouble(json['monthlyKm']) ?? 0.0,
      weeklyRunCount: _asInt(json['weeklyRunCount']) ?? 0,
      monthlyRunCount: _asInt(json['monthlyRunCount']) ?? 0,
      lastRunAt: _asDateTime(json['lastRunAt']),
      lastRunKm: _asDouble(json['lastRunKm']),
      cheerCount: _asInt(json['cheerCount']) ?? 0,
      updatedAt: _asDateTime(json['updatedAt']),
    );
  }

  /// 내 현황을 방에 동기화할 때 보내는 필드.
  /// `cheerCount` 는 넣지 않는다 — PATCH 라서 다른 사람이 누른 응원 수가 유지된다.
  Map<String, dynamic> toSyncJson() {
    return {
      'memberId': memberId,
      'nickname': nickname,
      'weeklyGoalKm': weeklyGoalKm,
      'monthlyGoalKm': monthlyGoalKm,
      'weeklyKm': double.parse(weeklyKm.toStringAsFixed(3)),
      'monthlyKm': double.parse(monthlyKm.toStringAsFixed(3)),
      'weeklyRunCount': weeklyRunCount,
      'monthlyRunCount': monthlyRunCount,
      'lastRunAt': lastRunAt?.toUtc().toIso8601String(),
      'lastRunKm': lastRunKm == null ? null : double.parse(lastRunKm!.toStringAsFixed(3)),
      'updatedAt': (updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
    };
  }

  GoalShareMember copyWith({
    String? nickname,
    double? weeklyGoalKm,
    double? monthlyGoalKm,
    double? weeklyKm,
    double? monthlyKm,
    int? weeklyRunCount,
    int? monthlyRunCount,
    int? cheerCount,
    DateTime? updatedAt,
  }) {
    return GoalShareMember(
      memberId: memberId,
      nickname: nickname ?? this.nickname,
      weeklyGoalKm: weeklyGoalKm ?? this.weeklyGoalKm,
      monthlyGoalKm: monthlyGoalKm ?? this.monthlyGoalKm,
      weeklyKm: weeklyKm ?? this.weeklyKm,
      monthlyKm: monthlyKm ?? this.monthlyKm,
      weeklyRunCount: weeklyRunCount ?? this.weeklyRunCount,
      monthlyRunCount: monthlyRunCount ?? this.monthlyRunCount,
      lastRunAt: lastRunAt,
      lastRunKm: lastRunKm,
      cheerCount: cheerCount ?? this.cheerCount,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static double? _asDouble(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static int? _asInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v);
    return null;
  }

  static DateTime? _asDateTime(Object? v) {
    if (v is String) return DateTime.tryParse(v)?.toLocal();
    if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
    return null;
  }
}

/// 방 하나의 상태 (멤버 목록 포함).
class GoalShareRoom {
  final String code;
  final DateTime? createdAt;

  /// 주간 달성률 높은 순으로 정렬된 멤버 목록 (동률이면 닉네임 순).
  final List<GoalShareMember> members;

  const GoalShareRoom({
    required this.code,
    this.createdAt,
    this.members = const [],
  });

  /// RTDB 의 방 JSON(`/sparkrun_rooms/{code}.json`)을 읽는다.
  /// 방이 없으면 null.
  static GoalShareRoom? fromJson(String code, Map<String, dynamic>? json) {
    if (json == null) return null;
    final rawMembers = json['members'];
    final members = <GoalShareMember>[];
    if (rawMembers is Map) {
      rawMembers.forEach((key, value) {
        if (value is Map) {
          members.add(
            GoalShareMember.fromJson(
              key.toString(),
              Map<String, dynamic>.from(value),
            ),
          );
        }
      });
    }
    members.sort((a, b) {
      final byPercent = b.weeklyPercent.compareTo(a.weeklyPercent);
      if (byPercent != 0) return byPercent;
      return a.nickname.compareTo(b.nickname);
    });
    final createdRaw = json['createdAt'];
    final createdAt =
        createdRaw is String ? DateTime.tryParse(createdRaw)?.toLocal() : null;
    return GoalShareRoom(
      code: code,
      createdAt: createdAt,
      members: List<GoalShareMember>.unmodifiable(members),
    );
  }
}

/// 로그인 없이 기기에 저장하는 내 프로필 (memberId · 닉네임 · 목표 · 참여 중인 방).
class GoalShareProfile {
  final String memberId;
  final String nickname;
  final double weeklyGoalKm;
  final double monthlyGoalKm;
  final String? roomCode;
  final DateTime? joinedAt;

  const GoalShareProfile({
    required this.memberId,
    required this.nickname,
    this.weeklyGoalKm = GoalShareLocalStore.defaultWeeklyGoalKm,
    this.monthlyGoalKm = GoalShareLocalStore.defaultMonthlyGoalKm,
    this.roomCode,
    this.joinedAt,
  });

  bool get hasRoom => roomCode != null && roomCode!.isNotEmpty;

  Map<String, dynamic> toJson() {
    return {
      'memberId': memberId,
      'nickname': nickname,
      'weeklyGoalKm': weeklyGoalKm,
      'monthlyGoalKm': monthlyGoalKm,
      'roomCode': roomCode,
      'joinedAt': joinedAt?.toUtc().toIso8601String(),
    };
  }

  static GoalShareProfile? fromJson(Map<String, dynamic> json) {
    final id = json['memberId'];
    if (id is! String || id.isEmpty) return null;
    final nicknameRaw = json['nickname'];
    final nickname = nicknameRaw is String && nicknameRaw.trim().isNotEmpty
        ? nicknameRaw.trim()
        : GoalShareLocalStore.defaultNickname();
    final weekly = json['weeklyGoalKm'];
    final monthly = json['monthlyGoalKm'];
    final room = json['roomCode'];
    final joined = json['joinedAt'];
    return GoalShareProfile(
      memberId: id,
      nickname: nickname,
      weeklyGoalKm: weekly is num
          ? weekly.toDouble()
          : GoalShareLocalStore.defaultWeeklyGoalKm,
      monthlyGoalKm: monthly is num
          ? monthly.toDouble()
          : GoalShareLocalStore.defaultMonthlyGoalKm,
      roomCode: room is String && room.isNotEmpty ? room : null,
      joinedAt: joined is String ? DateTime.tryParse(joined) : null,
    );
  }

  GoalShareProfile copyWith({
    String? nickname,
    double? weeklyGoalKm,
    double? monthlyGoalKm,
    String? roomCode,
    bool clearRoom = false,
    DateTime? joinedAt,
  }) {
    return GoalShareProfile(
      memberId: memberId,
      nickname: nickname ?? this.nickname,
      weeklyGoalKm: weeklyGoalKm ?? this.weeklyGoalKm,
      monthlyGoalKm: monthlyGoalKm ?? this.monthlyGoalKm,
      roomCode: clearRoom ? null : (roomCode ?? this.roomCode),
      joinedAt: clearRoom ? null : (joinedAt ?? this.joinedAt),
    );
  }
}

/// 내 프로필을 앱 문서 폴더의 JSON(`goal_share/profile.json`)에 저장한다.
/// 로그인이 없으므로 [memberId] 를 기기에서 한 번 만들고 계속 재사용한다.
class GoalShareLocalStore {
  GoalShareLocalStore({
    DirectoryProvider? directoryProvider,
    JsonFileWriter? writer,
    this.fileName = 'profile.json',
  })  : _directoryProvider = directoryProvider ?? getApplicationDocumentsDirectory,
        _writer = writer ?? writeJsonFile;

  static const double defaultWeeklyGoalKm = 20.0;
  static const double defaultMonthlyGoalKm = 80.0;

  final DirectoryProvider _directoryProvider;
  final JsonFileWriter _writer;
  final String fileName;
  File? _cachedFile;

  /// 기본 닉네임: 본명이 아닌 익명 `러너-XXXX` (알파벳 4글자).
  static String defaultNickname([Random? random]) {
    final rng = random ?? Random.secure();
    final buffer = StringBuffer('러너-');
    for (var i = 0; i < 4; i++) {
      buffer.write(GoalShareCode.alphabet[rng.nextInt(GoalShareCode.alphabet.length)]);
    }
    return buffer.toString();
  }

  /// 기기에서 한 번 만드는 익명 회원 ID (16바이트 → 32자 hex).
  static String generateMemberId([Random? random]) {
    final rng = random ?? Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  Future<File> _file() async {
    final cached = _cachedFile;
    if (cached != null) return cached;
    final dir = await _directoryProvider();
    final folder = Directory('${dir.path}/goal_share');
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    final file = File('${folder.path}/$fileName');
    _cachedFile = file;
    return file;
  }

  Future<GoalShareProfile?> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return GoalShareProfile.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(GoalShareProfile profile) async {
    final file = await _file();
    await _writer(file, jsonEncode(profile.toJson()));
  }

  /// 저장된 프로필을 읽고, 없으면 새 익명 프로필을 만들어 저장한다.
  Future<GoalShareProfile> loadOrCreate() async {
    final existing = await load();
    if (existing != null) return existing;
    final created = GoalShareProfile(
      memberId: generateMemberId(),
      nickname: defaultNickname(),
    );
    await save(created);
    return created;
  }
}

/// 목표 공유 서버 오류 (message 는 사용자에게 그대로 보여 줄 수 있는 문장).
class GoalShareException implements Exception {
  final String message;
  const GoalShareException(this.message);

  @override
  String toString() => message;
}

/// 목표 공유 백엔드 (REST). 테스트에서는 메모리 구현으로 바꿔 끼운다.
abstract class GoalShareBackend {
  /// 방 하나를 읽는다. 없으면 null.
  Future<Map<String, dynamic>?> fetchRoom(String code);

  /// 새 방 노드를 만든다 (`/sparkrun_rooms/{code}`).
  Future<void> createRoom(String code, DateTime createdAt);

  /// 내 현황을 쓴다 (`PATCH /sparkrun_rooms/{code}/members/{memberId}.json`).
  /// PATCH 라서 다른 사람이 누른 `cheerCount` 는 유지된다.
  Future<void> syncMemberStats(String code, GoalShareMember member);

  /// [memberId] 의 응원 수를 1 늘리고 새 값을 돌려준다.
  Future<int> cheer(String code, String memberId);

  /// 방에서 나간다 (`DELETE /sparkrun_rooms/{code}/members/{memberId}.json`).
  Future<void> deleteMember(String code, String memberId);
}

/// Firebase Realtime Database REST API 구현.
class FirebaseGoalShareBackend implements GoalShareBackend {
  FirebaseGoalShareBackend({
    this.databaseUrl = goalShareDatabaseUrl,
    Duration timeout = const Duration(seconds: 8),
  }) : _timeout = timeout;

  final String databaseUrl;
  final Duration _timeout;

  Uri _uri(String path) => Uri.parse('$databaseUrl/$path.json');

  Future<_HttpResult> _send(
    String method,
    Uri uri, {
    String? body,
    Map<String, String>? headers,
  }) async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.openUrl(method, uri).timeout(_timeout);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      headers?.forEach(request.headers.set);
      if (body != null) {
        // 한글 닉네임도 깨지지 않도록 UTF-8 바이트로 직접 보낸다.
        final bytes = utf8.encode(body);
        request.headers.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(_timeout);
      final text =
          await response.transform(utf8.decoder).join().timeout(_timeout);
      final etag = response.headers.value('etag');
      return _HttpResult(status: response.statusCode, body: text, etag: etag);
    } on TimeoutException {
      throw const GoalShareException('서버 응답이 늦어요. 인터넷 연결을 확인해 주세요.');
    } on SocketException {
      throw const GoalShareException('인터넷에 연결되어 있지 않아요. 연결을 확인해 주세요.');
    } on HandshakeException {
      throw const GoalShareException('보안 연결을 맺지 못했어요. 잠시 후 다시 시도해 주세요.');
    } on HttpException {
      throw const GoalShareException('목표 공유 서버에 연결하지 못했어요.');
    } finally {
      client.close(force: true);
    }
  }

  void _ensureOk(_HttpResult result) {
    if (result.status >= 200 && result.status < 300) return;
    if (result.status == 401 || result.status == 403) {
      throw const GoalShareException('목표 공유 서버에 접근할 수 없어요.');
    }
    throw GoalShareException('목표 공유 서버 오류가 났어요. (${result.status})');
  }

  @override
  Future<Map<String, dynamic>?> fetchRoom(String code) async {
    final result = await _send('GET', _uri(code));
    _ensureOk(result);
    if (result.body.trim().isEmpty || result.body.trim() == 'null') return null;
    try {
      final decoded = jsonDecode(result.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // 형식이 깨진 응답은 빈 방처럼 다룬다.
    }
    return null;
  }

  @override
  Future<void> createRoom(String code, DateTime createdAt) async {
    final result = await _send(
      'PUT',
      _uri(code),
      body: jsonEncode({
        'code': code,
        'createdAt': createdAt.toUtc().toIso8601String(),
      }),
    );
    _ensureOk(result);
  }

  @override
  Future<void> syncMemberStats(String code, GoalShareMember member) async {
    final result = await _send(
      'PATCH',
      _uri('$code/members/${member.memberId}'),
      body: jsonEncode(member.toSyncJson()),
    );
    _ensureOk(result);
  }

  @override
  Future<int> cheer(String code, String memberId) async {
    final uri = _uri('$code/members/$memberId/cheerCount');
    for (var attempt = 0; attempt < 3; attempt++) {
      final read = await _send(
        'GET',
        uri,
        headers: const {'X-Firebase-ETag': 'true'},
      );
      _ensureOk(read);
      final current = int.tryParse(read.body.trim()) ?? 0;
      final next = current + 1;
      final write = await _send(
        'PUT',
        uri,
        body: jsonEncode(next),
        headers: {
          if (read.etag != null && read.etag!.isNotEmpty) 'If-Match': read.etag!,
        },
      );
      if (write.status == 412) continue; // 다른 사람이 먼저 응원함 → 다시 읽는다.
      _ensureOk(write);
      return next;
    }
    throw const GoalShareException('응원을 보내지 못했어요. 잠시 후 다시 시도해 주세요.');
  }

  @override
  Future<void> deleteMember(String code, String memberId) async {
    final result = await _send('DELETE', _uri('$code/members/$memberId'));
    _ensureOk(result);
  }
}

class _HttpResult {
  final int status;
  final String body;
  final String? etag;

  const _HttpResult({required this.status, required this.body, this.etag});
}

/// 화면 표시용 문구 도우미.
class GoalShareFormat {
  GoalShareFormat._();

  /// `20.0` → `20`, `12.5` → `12.5`
  static String goal(double km) {
    if ((km - km.roundToDouble()).abs() < 0.05) return km.round().toString();
    return km.toStringAsFixed(1);
  }

  /// `12.4 / 20 km`
  static String distance(double km) => km.toStringAsFixed(1);

  /// `0%` ~ `125%` (부동소수점 오차로 57.5 가 57 로 내려가지 않게 아주 작은 값을 더한다)
  static String percent(double value) => '${(value + 1e-9).round()}%';

  /// 최근 완주 시각: `오늘 06:12 완주` · `어제 20:15 완주` · `12월 24일 07:30 완주`
  static String recentActivity(DateTime? time, DateTime now, {double? km}) {
    if (time == null) return '아직 러닝 기록이 없어요';
    final local = time.toLocal();
    final current = now.toLocal();
    final today = DateTime(current.year, current.month, current.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final label = switch (diff) {
      0 => '오늘 $hh:$mm',
      1 => '어제 $hh:$mm',
      _ => '${local.month}월 ${local.day}일 $hh:$mm',
    };
    final suffix = km == null ? '' : ' · ${km.toStringAsFixed(1)}km';
    return '$label$suffix 완주';
  }

  /// `HH:mm:ss`
  static String clock(DateTime time) {
    final t = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  /// 초대 문구.
  static String inviteText(String code, String nickname) {
    return '[$nickname] SparkRun 함께 달리기 초대\n'
        '방 코드: $code\n'
        'SparkRun 앱 > ≡ 메뉴 > 함께 달리기 > 방 코드 참여에 $code 를 입력하면 '
        '이번 주·이번 달 목표 달성률을 같이 볼 수 있어요!';
  }
}

/// '함께 달리기' 화면의 상태를 들고 있는 컨트롤러.
class GoalShareController extends ChangeNotifier {
  GoalShareController({
    required GoalShareBackend backend,
    required GoalShareLocalStore store,
    required Future<List<RunRecord>> Function() recordsProvider,
    DateTime Function()? now,
  })  : _backend = backend,
        _store = store,
        _recordsProvider = recordsProvider,
        _now = now ?? DateTime.now;

  final GoalShareBackend _backend;
  final GoalShareLocalStore _store;
  final Future<List<RunRecord>> Function() _recordsProvider;
  final DateTime Function() _now;

  GoalShareProfile? _profile;
  List<GoalShareMember> _members = const <GoalShareMember>[];
  bool _busy = false;
  bool _loaded = false;
  String? _error;
  String? _notice;
  DateTime? _lastSyncedAt;

  GoalShareProfile? get profile => _profile;
  bool get loaded => _loaded;
  bool get hasRoom => _profile?.hasRoom ?? false;
  String? get roomCode => _profile?.roomCode;
  List<GoalShareMember> get members => _members;
  bool get busy => _busy;
  String? get error => _error;
  String? get notice => _notice;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  DateTime get now => _now();

  GoalShareMember? get me {
    final id = _profile?.memberId;
    if (id == null) return null;
    for (final m in _members) {
      if (m.memberId == id) return m;
    }
    return null;
  }

  /// 친구 목록 = 나를 제외한 멤버 (주간 달성률 높은 순).
  List<GoalShareMember> get friends =>
      _members.where((m) => m.memberId != _profile?.memberId).toList();

  void clearMessages() {
    if (_error == null && _notice == null) return;
    _error = null;
    _notice = null;
    notifyListeners();
  }

  /// 저장된 내 프로필을 읽는다 (없으면 익명 프로필 생성).
  Future<void> loadLocal() async {
    _profile = await _store.loadOrCreate();
    _loaded = true;
    notifyListeners();
  }

  GoalShareMember _buildMyMember(GoalShareProfile profile, GoalShareStats stats) {
    return GoalShareMember(
      memberId: profile.memberId,
      nickname: profile.nickname,
      weeklyGoalKm: profile.weeklyGoalKm,
      monthlyGoalKm: profile.monthlyGoalKm,
      weeklyKm: stats.weeklyKm,
      monthlyKm: stats.monthlyKm,
      weeklyRunCount: stats.weeklyRunCount,
      monthlyRunCount: stats.monthlyRunCount,
      lastRunAt: stats.lastRunAt,
      lastRunKm: stats.lastRunKm,
      cheerCount: me?.cheerCount ?? 0,
      updatedAt: _now(),
    );
  }

  Future<GoalShareStats> _currentStats() async {
    List<RunRecord> records;
    try {
      records = await _recordsProvider();
    } catch (_) {
      records = const <RunRecord>[];
    }
    return GoalShareStats.fromRecords(records, now: _now());
  }

  Future<bool> _saveProfile(GoalShareProfile profile) async {
    _profile = profile;
    try {
      await _store.save(profile);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 방에 내 현황을 동기화하고 방 전체를 다시 읽는다.
  Future<void> refresh() async {
    final profile = _profile ?? await _store.loadOrCreate();
    _profile = profile;
    final code = profile.roomCode;
    if (code == null) return;
    _busy = true;
    notifyListeners();
    try {
      final stats = await _currentStats();
      final mine = _buildMyMember(profile, stats);
      await _backend.syncMemberStats(code, mine);
      await _fetchMembers(code);
      _error = null;
      _lastSyncedAt = _now();
    } on GoalShareException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = '목표를 동기화하지 못했어요. 잠시 후 다시 시도해 주세요.';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _fetchMembers(String code) async {
    final json = await _backend.fetchRoom(code);
    if (json == null) {
      _members = const <GoalShareMember>[];
      return;
    }
    _members = GoalShareRoom.fromJson(code, json)?.members ?? const [];
  }

  /// 화면에 들어왔을 때: 프로필을 읽고, 방에 있으면 동기화 + 방 조회.
  Future<void> enter() async {
    if (!_loaded || _profile == null) {
      await loadLocal();
    }
    if (hasRoom) {
      await refresh();
    }
  }

  static String _cleanNickname(String nickname) {
    final trimmed = nickname.trim();
    if (trimmed.isEmpty) return GoalShareLocalStore.defaultNickname();
    return trimmed.length > 16 ? trimmed.substring(0, 16) : trimmed;
  }

  double _validGoal(double km, double fallback) {
    if (!km.isFinite || km <= 0) return fallback;
    return km;
  }

  /// 새 방을 만들고 참여한다.
  Future<bool> createRoom({
    required String nickname,
    required double weeklyGoalKm,
    required double monthlyGoalKm,
  }) async {
    if (_busy) return false;
    _busy = true;
    _error = null;
    _notice = null;
    notifyListeners();
    try {
      final profile = _profile ?? await _store.loadOrCreate();
      String? code;
      for (var attempt = 0; attempt < 6; attempt++) {
        final candidate = GoalShareCode.generate();
        final existing = await _backend.fetchRoom(candidate);
        if (existing == null) {
          code = candidate;
          break;
        }
      }
      if (code == null) {
        _error = '방을 만들지 못했어요. 잠시 후 다시 시도해 주세요.';
        return false;
      }
      await _backend.createRoom(code, _now());
      final updated = profile.copyWith(
        nickname: _cleanNickname(nickname),
        weeklyGoalKm: _validGoal(weeklyGoalKm, GoalShareLocalStore.defaultWeeklyGoalKm),
        monthlyGoalKm: _validGoal(monthlyGoalKm, GoalShareLocalStore.defaultMonthlyGoalKm),
        roomCode: code,
        joinedAt: _now(),
      );
      await _saveProfile(updated);
      final stats = await _currentStats();
      await _backend.syncMemberStats(code, _buildMyMember(updated, stats));
      await _fetchMembers(code);
      _lastSyncedAt = _now();
      _notice = '방 $code 을(를) 만들었어요. 친구에게 코드를 공유해 보세요!';
      return true;
    } on GoalShareException catch (e) {
      _error = e.message;
      return false;
    } catch (_) {
      _error = '방을 만들지 못했어요. 잠시 후 다시 시도해 주세요.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// 방 코드로 참여한다.
  Future<bool> joinRoom({
    required String code,
    required String nickname,
    required double weeklyGoalKm,
    required double monthlyGoalKm,
  }) async {
    if (_busy) return false;
    final normalized = GoalShareCode.normalize(code);
    if (normalized == null) {
      _error = '방 코드는 RUN-XXXX 형식이에요. (예: RUN-AB12)';
      _notice = null;
      notifyListeners();
      return false;
    }
    _busy = true;
    _error = null;
    _notice = null;
    notifyListeners();
    try {
      final roomJson = await _backend.fetchRoom(normalized);
      if (roomJson == null) {
        _error = '방을 찾을 수 없어요. 코드를 확인해 주세요.';
        return false;
      }
      final profile = _profile ?? await _store.loadOrCreate();
      final updated = profile.copyWith(
        nickname: _cleanNickname(nickname),
        weeklyGoalKm: _validGoal(weeklyGoalKm, GoalShareLocalStore.defaultWeeklyGoalKm),
        monthlyGoalKm: _validGoal(monthlyGoalKm, GoalShareLocalStore.defaultMonthlyGoalKm),
        roomCode: normalized,
        joinedAt: _now(),
      );
      await _saveProfile(updated);
      final stats = await _currentStats();
      await _backend.syncMemberStats(normalized, _buildMyMember(updated, stats));
      await _fetchMembers(normalized);
      _lastSyncedAt = _now();
      _notice = '$normalized 방에 참여했어요!';
      return true;
    } on GoalShareException catch (e) {
      _error = e.message;
      return false;
    } catch (_) {
      _error = '방에 참여하지 못했어요. 잠시 후 다시 시도해 주세요.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// 주간 · 월간 목표를 바꾸고 방에 바로 반영한다.
  Future<void> updateGoals({
    required double weeklyGoalKm,
    required double monthlyGoalKm,
  }) async {
    final profile = _profile;
    if (profile == null || _busy) return;
    final updated = profile.copyWith(
      weeklyGoalKm: _validGoal(weeklyGoalKm, profile.weeklyGoalKm),
      monthlyGoalKm: _validGoal(monthlyGoalKm, profile.monthlyGoalKm),
    );
    await _saveProfile(updated);
    notifyListeners();
    if (updated.hasRoom) {
      await refresh();
    }
  }

  /// 닉네임만 바꾼다 (방에 있으면 함께 반영).
  Future<void> updateNickname(String nickname) async {
    final profile = _profile;
    if (profile == null || _busy) return;
    final updated = profile.copyWith(nickname: _cleanNickname(nickname));
    await _saveProfile(updated);
    notifyListeners();
    if (updated.hasRoom) {
      await refresh();
    }
  }

  /// 친구에게 응원 보내기 (👏 +1).
  Future<void> cheerMember(String memberId) async {
    final code = roomCode;
    final profile = _profile;
    if (code == null || profile == null || memberId == profile.memberId) return;
    try {
      final count = await _backend.cheer(code, memberId);
      _members = _members
          .map((m) => m.memberId == memberId ? m.copyWith(cheerCount: count) : m)
          .toList();
      _error = null;
      _notice = '${_memberName(memberId)}님에게 응원을 보냈어요 👏';
      notifyListeners();
    } on GoalShareException catch (e) {
      _error = e.message;
      notifyListeners();
    } catch (_) {
      _error = '응원을 보내지 못했어요. 잠시 후 다시 시도해 주세요.';
      notifyListeners();
    }
  }

  String _memberName(String memberId) {
    for (final m in _members) {
      if (m.memberId == memberId) return m.nickname;
    }
    return '친구';
  }

  /// 방에서 나간다. (내 항목을 방에서 지우고 기기 프로필의 방 코드만 비운다)
  Future<void> leaveRoom() async {
    final profile = _profile;
    final code = profile?.roomCode;
    if (profile == null || code == null || _busy) return;
    _busy = true;
    notifyListeners();
    try {
      await _backend.deleteMember(code, profile.memberId);
    } catch (_) {
      // 서버 삭제가 실패해도 내 기기에서는 나간다.
    }
    await _saveProfile(profile.copyWith(clearRoom: true));
    _members = const <GoalShareMember>[];
    _lastSyncedAt = null;
    _notice = '방에서 나왔어요.';
    _error = null;
    _busy = false;
    notifyListeners();
  }

  /// 러닝 완주 직후 조용히 내 현황만 동기화한다. (방에 참여 중일 때만)
  Future<bool> syncAfterRun() async {
    if (_profile == null) {
      try {
        _profile = await _store.loadOrCreate();
      } catch (_) {
        return false;
      }
    }
    final code = _profile?.roomCode;
    if (code == null) return false;
    try {
      final stats = await _currentStats();
      await _backend.syncMemberStats(code, _buildMyMember(_profile!, stats));
      _lastSyncedAt = _now();
      return true;
    } catch (_) {
      return false;
    }
  }
}
