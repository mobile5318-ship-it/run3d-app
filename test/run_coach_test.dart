import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/live_run_tracker.dart';
import 'package:run3d/services/run_coach.dart';

/// 위도 1도에 해당하는 거리(m). (SparkRun haversine의 지구 반지름 6371000m 기준)
const double _metersPerDegreeLat = 6371000.0 * 3.141592653589793 / 180.0;

double _latAt(double metersNorth) =>
    36.0500 + metersNorth / _metersPerDegreeLat;

const double _baseLon = 129.3600;

void main() {
  group('말하기 형식', () {
    test('거리(km)를 킬로미터·미터로 읽는다', () {
      expect(RunCoach.formatKmSpeech(5.0), '5킬로미터');
      expect(RunCoach.formatKmSpeech(4.0), '4킬로미터');
      expect(RunCoach.formatKmSpeech(0.8), '800미터');
      expect(RunCoach.formatKmSpeech(0.03), '30미터');
      expect(RunCoach.formatKmSpeech(2.99), '2킬로미터 990미터');
      expect(RunCoach.formatKmSpeech(4.25), '4킬로미터 250미터');
      expect(RunCoach.formatKmSpeech(0.995), '1킬로미터');
    });

    test('초를 분·초·시간으로 읽는다', () {
      expect(RunCoach.formatDurationSpeech(370), '6분 10초');
      expect(RunCoach.formatDurationSpeech(360), '6분');
      expect(RunCoach.formatDurationSpeech(45), '45초');
      expect(RunCoach.formatDurationSpeech(3725), '1시간 2분 5초');
      expect(RunCoach.formatDurationSpeech(0), '0초');
      expect(RunCoach.formatPaceSpeech(357.5), '5분 58초');
    });
  });

  group('RunGoal 설정', () {
    test('기본값은 5.0km / 30분이고 목표 페이스는 6:00/km다', () {
      const goal = RunGoal();
      expect(goal.targetKm, 5.0);
      expect(goal.targetMinutes, 30.0);
      expect(goal.targetSeconds, 1800.0);
      expect(goal.targetPaceSecondsPerKm, 360.0);
      expect(goal.kmLabel, '5.0 km');
      expect(goal.minutesLabel, '30분');
    });

    test('거리는 0.5km, 시간은 1분 단위로 조절하고 범위를 지킨다', () {
      const goal = RunGoal();
      expect(goal.adjustedKm(0.5),
          const RunGoal(targetKm: 5.5, targetMinutes: 30));
      expect(goal.adjustedKm(-0.5),
          const RunGoal(targetKm: 4.5, targetMinutes: 30));
      expect(goal.adjustedMinutes(5),
          const RunGoal(targetKm: 5.0, targetMinutes: 35));
      expect(goal.adjustedMinutes(-1),
          const RunGoal(targetKm: 5.0, targetMinutes: 29));

      expect(const RunGoal(targetKm: 1.0).adjustedKm(-0.5).targetKm,
          RunGoal.minKm);
      expect(const RunGoal(targetKm: 100.0).adjustedKm(0.5).targetKm,
          RunGoal.maxKm);
      expect(
          const RunGoal(targetMinutes: 5.0).adjustedMinutes(-1).targetMinutes,
          RunGoal.minMinutes);
      expect(
          const RunGoal(targetMinutes: 600.0).adjustedMinutes(1).targetMinutes,
          RunGoal.maxMinutes);
    });
  });

  group('1km 구간 코칭 멘트', () {
    test('목표 코칭이 꺼져 있으면 구간 페이스만 안내한다', () {
      final result = RunCoach.buildKmFeedback(
        km: 1,
        splitSeconds: 370,
        elapsedSeconds: 370,
        totalDistanceMeters: 1000,
        goal: null,
      );
      expect(result.status, KmCoachStatus.splitOnly);
      expect(result.speech, '1킬로미터 통과, 이번 구간 페이스는 6분 10초입니다.');
      expect(result.remainingKm, isNull);
      expect(result.requiredPaceSecondsPerKm, isNull);
      // 목표 모드 멘트("현재 구간 페이스")와 다른 자유 러닝 전용 문구다.
      expect(result.speech, isNot(contains('남은 거리')));
    });

    test('목표 5km 30분 · 1km를 6분에 통과하면 남은 4km를 6분 페이스로 안내한다', () {
      final result = RunCoach.buildKmFeedback(
        km: 1,
        splitSeconds: 360,
        elapsedSeconds: 360,
        totalDistanceMeters: 1000,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(result.status, KmCoachStatus.onTrack);
      expect(result.remainingKm, closeTo(4.0, 1e-9));
      expect(result.remainingSeconds, closeTo(1440.0, 1e-9));
      expect(result.requiredPaceSecondsPerKm, closeTo(360.0, 1e-9));
      expect(
        result.speech,
        '1킬로미터 통과. 현재 구간 페이스는 6분입니다. '
        '목표 시간 안에 완주하려면 남은 거리 4킬로미터를 킬로미터당 6분 페이스로 이어가세요.',
      );
    });

    test('남은 시간 / 남은 거리로 필요 페이스를 계산한다 (2km, 6분 10초 페이스)', () {
      final result = RunCoach.buildKmFeedback(
        km: 2,
        splitSeconds: 370,
        elapsedSeconds: 730,
        totalDistanceMeters: 2000,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      // 남은 시간 1070초, 남은 거리 3km → 필요 페이스 356.67초/km (5분 57초)
      expect(result.remainingSeconds, closeTo(1070.0, 1e-9));
      expect(result.remainingKm, closeTo(3.0, 1e-9));
      expect(result.requiredPaceSecondsPerKm, closeTo(1070.0 / 3.0, 1e-6));
      expect(result.status, KmCoachStatus.onTrack);
      expect(result.speech, contains('2킬로미터 통과. 현재 구간 페이스는 6분 10초입니다.'));
      expect(result.speech, contains('남은 거리 3킬로미터를 킬로미터당 5분 57초 페이스로 이어가세요.'));
    });

    test('목표 거리를 완주하면 목표 시간보다 빨랐는지에 따라 완주 멘트로 분기한다', () {
      final faster = RunCoach.buildKmFeedback(
        km: 5,
        splitSeconds: 350,
        elapsedSeconds: 1750,
        totalDistanceMeters: 5030,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(faster.status, KmCoachStatus.goalReached);
      expect(
        faster.speech,
        '5킬로미터 통과. 현재 구간 페이스는 5분 50초입니다. '
        '목표 거리 5킬로미터를 완주했어요. 목표 시간 30분보다 50초 빨리 완주했어요. 수고하셨어요!',
      );

      final exact = RunCoach.buildKmFeedback(
        km: 5,
        splitSeconds: 360,
        elapsedSeconds: 1800,
        totalDistanceMeters: 5000,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(exact.status, KmCoachStatus.goalReached);
      expect(exact.speech, contains('목표 시간 30분에 딱 맞춰 완주했어요. 수고하셨어요!'));

      final slower = RunCoach.buildKmFeedback(
        km: 5,
        splitSeconds: 400,
        elapsedSeconds: 1850,
        totalDistanceMeters: 5010,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(slower.status, KmCoachStatus.goalReached);
      expect(
        slower.speech,
        contains('목표 시간 30분은 50초 넘겼지만, 끝까지 완주했어요. 수고하셨어요!'),
      );
    });

    test('목표 거리는 GPS 오차 25m 이내면 완주로 본다', () {
      final within = RunCoach.buildKmFeedback(
        km: 5,
        splitSeconds: 360,
        elapsedSeconds: 1800,
        totalDistanceMeters: 4980,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(within.status, KmCoachStatus.goalReached);

      final notYet = RunCoach.buildKmFeedback(
        km: 4,
        splitSeconds: 360,
        elapsedSeconds: 1700,
        totalDistanceMeters: 4970,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(notYet.status, KmCoachStatus.tooLoose);
      expect(notYet.speech, contains('남은 거리 30미터는 편한 페이스로 이어가세요.'));
    });

    test('목표 시간을 초과했으면 오류 없이 격려 멘트로 바꾼다', () {
      final result = RunCoach.buildKmFeedback(
        km: 4,
        splitSeconds: 360,
        elapsedSeconds: 1900,
        totalDistanceMeters: 4010,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(result.status, KmCoachStatus.overtime);
      expect(result.remainingSeconds, closeTo(-100.0, 1e-9));
      expect(result.requiredPaceSecondsPerKm, isNull);
      expect(
        result.speech,
        '4킬로미터 통과. 현재 구간 페이스는 6분입니다. '
        '목표 시간 30분을 1분 40초 넘겼어요. '
        '남은 거리 990미터는 서두르지 말고 편한 페이스로 끝까지 이어가세요. 힘내세요!',
      );
    });

    test('필요 페이스가 비현실적으로 빠르면 촉박하다고 안내한다', () {
      // 목표 10km 30분(3:00/km). 1km를 8분 20초에 통과 → 남은 9km를 21분 40초에 → 144.4초/km
      final result = RunCoach.buildKmFeedback(
        km: 1,
        splitSeconds: 500,
        elapsedSeconds: 500,
        totalDistanceMeters: 1000,
        goal: const RunGoal(targetKm: 10.0, targetMinutes: 30.0),
      );
      expect(result.status, KmCoachStatus.tooTight);
      expect(result.requiredPaceSecondsPerKm, closeTo(1300.0 / 9.0, 1e-6));
      expect(result.speech, contains('남은 시간이 촉박해요.'));
      expect(result.speech, contains('무리하지 말고 할 수 있는 만큼 힘내 보세요!'));
    });

    test('필요 페이스가 아주 느려도 되면 여유롭다고 안내한다', () {
      // 목표 5km 120분. 1km를 5분에 통과 → 남은 4km를 115분에 → 1725초/km
      final result = RunCoach.buildKmFeedback(
        km: 1,
        splitSeconds: 300,
        elapsedSeconds: 300,
        totalDistanceMeters: 1000,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 120.0),
      );
      expect(result.status, KmCoachStatus.tooLoose);
      expect(result.requiredPaceSecondsPerKm, closeTo(1725.0, 1e-6));
      expect(result.speech, contains('남은 시간이 넉넉해요.'));
    });

    test('구간 시간이 비정상이어도 예외 없이 처리한다', () {
      final result = RunCoach.buildKmFeedback(
        km: 1,
        splitSeconds: 0,
        elapsedSeconds: 0,
        totalDistanceMeters: 1000,
        goal: null,
      );
      expect(result.speech, '1킬로미터 통과, 이번 구간 페이스는 계산할 수 없습니다.');
    });
  });

  group('시작 · 완주 멘트', () {
    test('목표가 있으면 목표 거리 · 시간 · 목표 페이스를 안내한다', () {
      final withGoal = RunCoach.buildStartMessage(
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(withGoal, contains('오늘 목표는 5킬로미터를 30분 안에 완주하는 거예요.'));
      expect(withGoal, contains('목표 페이스는 킬로미터당 6분입니다. 화이팅!'));

      final withoutGoal = RunCoach.buildStartMessage();
      expect(withoutGoal, contains('1킬로미터마다 이번 구간 페이스를 알려드릴게요.'));
    });

    test('완주 멘트는 목표 달성 여부를 반영한다', () {
      final achieved = RunCoach.buildFinishMessage(
        totalDistanceMeters: 5050,
        elapsedSeconds: 1750,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(achieved, contains('총 거리 5킬로미터 100미터, 기록은 29분 10초입니다.'));
      expect(achieved, contains('목표 거리를 달성했어요.'));

      final short = RunCoach.buildFinishMessage(
        totalDistanceMeters: 3000,
        elapsedSeconds: 1500,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(short, contains('총 거리 3킬로미터, 기록은 25분입니다. 수고하셨어요!'));
      expect(short, isNot(contains('목표 거리를 달성')));
    });
  });

  group('LiveRunTracker 연동', () {
    test('6:00/km 일정 페이스로 1km를 달리면 1km 마커와 구간 시간으로 코칭 멘트가 계산된다', () {
      final t0 = DateTime(2026, 12, 25, 6, 30, 0);
      final tracker = LiveRunTracker()..start(t0);
      // 10초마다 27.78m → 2.778 m/s (6:00/km). 37개 지점이면 약 1.03km.
      for (var i = 0; i <= 37; i++) {
        final result = tracker.addPosition(
          LiveSample(
            lat: _latAt(i * 27.78),
            lon: _baseLon,
            time: t0.add(Duration(seconds: i * 10)),
            accuracy: 5,
          ),
        );
        expect(result.accepted, isTrue);
      }

      expect(tracker.kmMarkers.length, 1);
      final marker = tracker.kmMarkers.first;
      expect(marker.km, 1);
      final split = tracker.elapsed[marker.index];
      expect(split, closeTo(360.0, 0.01));

      final result = RunCoach.buildKmFeedback(
        km: marker.km,
        splitSeconds: split,
        elapsedSeconds: split,
        totalDistanceMeters: tracker.totalDistance,
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
      );
      expect(result.status, KmCoachStatus.onTrack);
      expect(result.speech, contains('1킬로미터 통과. 현재 구간 페이스는 6분입니다.'));
      expect(result.speech, contains('남은 거리 3킬로미터 970미터를'));
      expect(result.speech, contains('킬로미터당 6분 3초 페이스로 이어가세요.'));
    });
  });

  group('일시정지 · 재개 음성 안내 (v1.7.0)', () {
    test('일시정지 멘트와 재개 멘트가 정해져 있다', () {
      expect(RunCoach.pauseSpeech, '운동을 일시정지합니다');
      expect(RunCoach.resumeSpeech, '운동을 다시 시작합니다');
    });
  });
}
