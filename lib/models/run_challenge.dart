/// 챌린지 종류 (v1.6.0).
enum ChallengePeriod {
  /// 이번 주(월~일) 거리 챌린지.
  weekly,

  /// 이번 달 거리 챌린지.
  monthly,

  /// 기간 없이 한 번 달성하면 계속 유지되는 퀘스트형 챌린지.
  quest,
}

/// 챌린지 정의 한 개.
class Challenge {
  /// 템플릿 id. 예: `weekly_5k`
  final String id;

  /// 스탬프 도장에 찍히는 짧은 문구. 예: `5K`, `100K`, `3일`
  final String badge;

  final String title;
  final String description;
  final ChallengePeriod period;

  /// 거리 챌린지 목표(km).
  final double? targetKm;

  /// 첫 러닝 같은 횟수 퀘스트 목표(회).
  final int? targetRuns;

  /// 연속 러닝 퀘스트 목표(일).
  final int? targetStreakDays;

  const Challenge({
    required this.id,
    required this.badge,
    required this.title,
    required this.description,
    required this.period,
    this.targetKm,
    this.targetRuns,
    this.targetStreakDays,
  });
}

/// 획득한 스탬프 한 장. 로컬 저장소에 영구 보관된다.
class RunStamp {
  /// 챌린지 인스턴스 고유 id. 예: `weekly_5k@W20261221`
  final String id;

  final String challengeId;
  final String badge;
  final String title;
  final String periodKey;
  final DateTime earnedAt;

  const RunStamp({
    required this.id,
    required this.challengeId,
    required this.badge,
    required this.title,
    required this.periodKey,
    required this.earnedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'challengeId': challengeId,
      'badge': badge,
      'title': title,
      'periodKey': periodKey,
      'earnedAt': earnedAt.toIso8601String(),
    };
  }

  static RunStamp? fromJson(Map<String, dynamic> json) {
    try {
      final id = json['id'];
      final challengeId = json['challengeId'];
      final earnedRaw = json['earnedAt'];
      if (id is! String || challengeId is! String || earnedRaw is! String) {
        return null;
      }
      final earnedAt = DateTime.tryParse(earnedRaw);
      if (earnedAt == null) return null;
      return RunStamp(
        id: id,
        challengeId: challengeId,
        badge: json['badge'] is String ? json['badge'] as String : '★',
        title: json['title'] is String ? json['title'] as String : '챌린지',
        periodKey: json['periodKey'] is String ? json['periodKey'] as String : '',
        earnedAt: earnedAt,
      );
    } catch (_) {
      return null;
    }
  }
}
