import 'package:run3d/services/goal_share_service.dart';

/// 메모리 목표 공유 백엔드 (REST 대신 테스트용).
class FakeGoalShareBackend implements GoalShareBackend {
  final Map<String, Map<String, dynamic>> rooms = <String, Map<String, dynamic>>{};
  final List<String> calls = <String>[];
  int cheerCalls = 0;
  String? failOn;
  String? failMessage;

  void _maybeFail(String op) {
    if (failOn == op) {
      throw GoalShareException(failMessage ?? '서버 오류');
    }
  }

  Map<String, dynamic> _room(String code) {
    return rooms.putIfAbsent(
      code,
      () => <String, dynamic>{
        'code': code,
        'createdAt': DateTime.utc(2026, 12, 26, 7).toIso8601String(),
        'members': <String, dynamic>{},
      },
    );
  }

  @override
  Future<Map<String, dynamic>?> fetchRoom(String code) async {
    calls.add('fetchRoom:$code');
    _maybeFail('fetchRoom');
    final room = rooms[code];
    if (room == null) return null;
    final members = (room['members'] as Map).cast<String, dynamic>();
    return <String, dynamic>{
      'code': room['code'],
      'createdAt': room['createdAt'],
      'members': <String, dynamic>{
        for (final entry in members.entries)
          entry.key: Map<String, dynamic>.from(entry.value as Map),
      },
    };
  }

  @override
  Future<void> createRoom(String code, DateTime createdAt) async {
    calls.add('createRoom:$code');
    _maybeFail('createRoom');
    rooms[code] = <String, dynamic>{
      'code': code,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'members': <String, dynamic>{},
    };
  }

  @override
  Future<void> syncMemberStats(String code, GoalShareMember member) async {
    calls.add('sync:${member.memberId}');
    _maybeFail('sync');
    final room = _room(code);
    final members = room['members'] as Map<String, dynamic>;
    final existing = members[member.memberId];
    members[member.memberId] = <String, dynamic>{
      if (existing is Map) ...Map<String, dynamic>.from(existing),
      ...member.toSyncJson(),
    };
  }

  @override
  Future<int> cheer(String code, String memberId) async {
    calls.add('cheer:$memberId');
    cheerCalls++;
    _maybeFail('cheer');
    final members = rooms[code]!['members'] as Map<String, dynamic>;
    final member = Map<String, dynamic>.from(members[memberId] as Map);
    final next = ((member['cheerCount'] as num?)?.toInt() ?? 0) + 1;
    member['cheerCount'] = next;
    members[memberId] = member;
    return next;
  }

  @override
  Future<void> deleteMember(String code, String memberId) async {
    calls.add('delete:$memberId');
    _maybeFail('delete');
    final members = rooms[code]?['members'] as Map<String, dynamic>?;
    members?.remove(memberId);
  }

  /// 다른 친구를 방에 직접 넣는다 (테스트 준비용).
  void seedFriend(
    String code,
    String memberId, {
    required String nickname,
    double weeklyKm = 0,
    double monthlyKm = 0,
    double weeklyGoalKm = 20,
    double monthlyGoalKm = 80,
    int weeklyRunCount = 0,
    int monthlyRunCount = 0,
    DateTime? lastRunAt,
    double? lastRunKm,
    int cheerCount = 0,
  }) {
    final room = _room(code);
    final members = room['members'] as Map<String, dynamic>;
    members[memberId] = <String, dynamic>{
      'memberId': memberId,
      'nickname': nickname,
      'weeklyGoalKm': weeklyGoalKm,
      'monthlyGoalKm': monthlyGoalKm,
      'weeklyKm': weeklyKm,
      'monthlyKm': monthlyKm,
      'weeklyRunCount': weeklyRunCount,
      'monthlyRunCount': monthlyRunCount,
      'lastRunAt': lastRunAt?.toUtc().toIso8601String(),
      'lastRunKm': lastRunKm,
      'cheerCount': cheerCount,
    };
  }

  /// 방에 저장된 멤버의 원시 JSON 맵 (검증용).
  Map<String, dynamic>? memberJson(String code, String memberId) {
    final members = rooms[code]?['members'] as Map<String, dynamic>?;
    final raw = members?[memberId];
    return raw is Map ? Map<String, dynamic>.from(raw) : null;
  }
}
