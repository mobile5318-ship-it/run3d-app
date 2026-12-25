import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/weather_service.dart';

Map<String, dynamic> _forecast({
  String time = '2026-12-25T07:15',
  double? temperature = 3.0,
  double? apparent = 1.0,
  int? code = 0,
  double? wind = 2.0,
  double? gust = 4.0,
  double? precip = 0.0,
  int? isDay = 1,
  List<double>? uv = const [0.0, 0.8, 1.5],
}) {
  return {
    'current': {
      'time': time,
      'temperature_2m': temperature,
      'apparent_temperature': apparent,
      'relative_humidity_2m': 45,
      'precipitation': precip,
      'weather_code': code,
      'wind_speed_10m': wind,
      'wind_gusts_10m': gust,
      'is_day': isDay,
    },
    'hourly': {
      'time': ['2026-12-25T06:00', '2026-12-25T07:00', '2026-12-25T08:00'],
      'uv_index': uv,
    },
  };
}

void main() {
  group('WeatherReport 파싱', () {
    test('Open-Meteo 현재 날씨와 대기질 응답을 파싱한다', () {
      final report = WeatherReport.fromOpenMeteo(
        _forecast(
          temperature: -8.2,
          apparent: -14.0,
          code: 0,
          wind: 2.5,
          gust: 4.0,
        ),
        air: {
          'current': {'pm2_5': 12.0, 'pm10': 20.0},
        },
      );
      expect(report, isNotNull);
      expect(report!.temperatureC, -8.2);
      expect(report.apparentC, -14.0);
      expect(report.weatherCode, 0);
      expect(report.windMps, 2.5);
      expect(report.gustMps, 4.0);
      expect(report.precipitationMm, 0.0);
      expect(report.humidity, 45);
      expect(report.uvIndex, 0.8);
      expect(report.pm25, 12.0);
      expect(report.isDay, isTrue);
    });

    test('응답이 없거나 값이 모두 비면 null을 돌려준다', () {
      expect(WeatherReport.fromOpenMeteo(null), isNull);
      expect(WeatherReport.fromOpenMeteo({}), isNull);
      expect(
        WeatherReport.fromOpenMeteo({
          'current': {'time': '2026-12-25T07:15'},
        }),
        isNull,
      );
      expect(
        WeatherReport.fromOpenMeteo(_forecast(temperature: null, code: null)),
        isNull,
      );
      // 대기질 응답이 없어도 날씨는 그대로 파싱한다.
      final noAir = WeatherReport.fromOpenMeteo(_forecast());
      expect(noAir, isNotNull);
      expect(noAir!.pm25, isNull);
    });

    test('is_day 0은 밤(false)으로 파싱한다', () {
      final report = WeatherReport.fromOpenMeteo(_forecast(isDay: 0));
      expect(report!.isDay, isFalse);
    });
  });

  group('API 주소', () {
    test('예보 주소는 좌표 · 현재 변수 · m/s 풍속 · UV 시간대를 포함한다', () {
      final uri = WeatherService.forecastUri(36.05, 129.36);
      expect(uri.host, 'api.open-meteo.com');
      expect(uri.path, '/v1/forecast');
      expect(uri.queryParameters['latitude'], '36.05000');
      expect(uri.queryParameters['longitude'], '129.36000');
      expect(uri.queryParameters['wind_speed_unit'], 'ms');
      expect(uri.queryParameters['current'], contains('weather_code'));
      expect(uri.queryParameters['current'], contains('apparent_temperature'));
      expect(uri.queryParameters['hourly'], 'uv_index');
    });

    test('대기질 주소는 air-quality-api 호스트와 pm2_5를 쓴다', () {
      final uri = WeatherService.airQualityUri(36.05, 129.36);
      expect(uri.host, 'air-quality-api.open-meteo.com');
      expect(uri.path, '/v1/air-quality');
      expect(uri.queryParameters['current'], contains('pm2_5'));
    });
  });

  group('WeatherService 오프라인 폴백', () {
    test('네트워크 연결을 만들 수 없으면 예외 없이 null을 돌려준다', () async {
      final service = WeatherService(
        clientFactory: () => throw const SocketException('offline'),
      );
      final report = await service.fetch(36.05, 129.36);
      expect(report, isNull);
    });
  });

  group('날씨 문구 · 러닝 주의사항', () {
    test('WMO 코드를 한국어 날씨 상태로 바꾼다', () {
      expect(WeatherAdvisory.conditionLabel(0), '맑음');
      expect(WeatherAdvisory.conditionLabel(2), '구름 조금');
      expect(WeatherAdvisory.conditionLabel(63), '비');
      expect(WeatherAdvisory.conditionLabel(73), '눈');
      expect(WeatherAdvisory.conditionLabel(95), '천둥번개');
      expect(WeatherAdvisory.conditionLabel(null), isNull);
      expect(WeatherAdvisory.conditionLabel(999), isNull);
    });

    test('기온을 영하/영상 형식으로 읽는다', () {
      expect(WeatherAdvisory.formatCelsius(-3.4), '영하 3도');
      expect(WeatherAdvisory.formatCelsius(-0.2), '0도');
      expect(WeatherAdvisory.formatCelsius(0), '0도');
      expect(WeatherAdvisory.formatCelsius(12.6), '13도');
    });

    test('한파 날에는 체감 온도와 방한 주의사항을 안내한다', () {
      final report = WeatherReport.fromOpenMeteo(
        _forecast(temperature: -8.2, apparent: -14.0, code: 0, wind: 2.5),
      )!;
      final speech = WeatherAdvisory.buildWeatherSpeech(report);
      expect(
        speech,
        '지금 이 지역 날씨는 맑음, 기온은 영하 8도, 체감 온도는 영하 14도입니다. '
        '체감 온도가 낮아요. 장갑과 귀마개를 챙기고 충분히 몸을 풀어 주세요.',
      );
    });

    test('폭염 · 한파 · 비 · 눈 · 천둥 · 안개 · 강풍 · 자외선 · 미세먼지 주의사항을 만든다', () {
      // 폭염
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(temperatureC: 34, apparentC: 37, weatherCode: 0),
        ),
        contains(contains('폭염 수준이에요')),
      );
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(temperatureC: 31, apparentC: 32, weatherCode: 0),
        ),
        contains(contains('기온이 높아요')),
      );
      // 한파
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(
              temperatureC: -16, apparentC: -20, weatherCode: 0),
        ),
        contains(contains('한파 수준이에요')),
      );
      // 비
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(
              temperatureC: 15,
              apparentC: 15,
              weatherCode: 63,
              precipitationMm: 1.2),
        ),
        contains(contains('비가 와요')),
      );
      // 눈
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(temperatureC: -2, apparentC: -2, weatherCode: 73),
        ),
        contains(contains('눈이 와요')),
      );
      // 천둥번개
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(temperatureC: 20, apparentC: 20, weatherCode: 95),
        ),
        contains(contains('천둥번개가 예상돼요')),
      );
      // 안개
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(temperatureC: 5, apparentC: 5, weatherCode: 45),
        ),
        contains(contains('안개가 짙어요')),
      );
      // 강풍 (풍속 8m/s 이상 또는 순간 풍속 12m/s 이상)
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(
              temperatureC: 10, apparentC: 10, weatherCode: 1, windMps: 8.5),
        ),
        contains(contains('바람이 강해요')),
      );
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(
              temperatureC: 10,
              apparentC: 10,
              weatherCode: 1,
              windMps: 3,
              gustMps: 13),
        ),
        contains(contains('바람이 강해요')),
      );
      // 자외선
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(
              temperatureC: 22, apparentC: 22, weatherCode: 0, uvIndex: 7.5),
        ),
        contains(contains('자외선이 강해요')),
      );
      // 미세먼지
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(
              temperatureC: 10, apparentC: 10, weatherCode: 1, pm25: 50),
        ),
        contains(contains('초미세먼지가 나빠요')),
      );
      expect(
        WeatherAdvisory.cautions(
          const WeatherReport(
              temperatureC: 10, apparentC: 10, weatherCode: 1, pm25: 90),
        ),
        contains(contains('초미세먼지가 매우 나빠요')),
      );
    });

    test('좋은 날씨에는 러닝하기 좋다는 멘트를 붙인다', () {
      final report = WeatherReport.fromOpenMeteo(
        _forecast(temperature: 15, apparent: 15, code: 0, wind: 2.0, isDay: 1),
      )!;
      final speech = WeatherAdvisory.buildWeatherSpeech(report);
      expect(speech, '지금 이 지역 날씨는 맑음, 기온은 15도입니다. 러닝하기 좋은 날씨예요.');
      expect(WeatherAdvisory.cautions(report), isEmpty);
    });

    test('주의사항이 많아도 음성 멘트는 최대 2개만 읽는다', () {
      final report = WeatherReport.fromOpenMeteo(
        _forecast(
          temperature: 18,
          apparent: 18,
          code: 63,
          precip: 1.2,
          wind: 9.0,
          gust: 13.0,
          uv: const [2.0, 7.5, 7.5],
          isDay: 1,
        ),
        air: {
          'current': {'pm2_5': 80.0},
        },
      )!;
      final all = WeatherAdvisory.cautions(report);
      expect(all.length, greaterThanOrEqualTo(4));
      expect(all.first, contains('비가 와요'));

      final speech = WeatherAdvisory.buildWeatherSpeech(report);
      expect(speech, contains('비가 와요'));
      expect(speech, contains('바람이 강해요'));
      expect(speech, contains('바람은 초속 9미터, 순간 풍속은 초속 13미터입니다.'));
      expect(speech, isNot(contains('자외선이 강해요')));
      expect(speech, isNot(contains('초미세먼지')));
    });

    test('밤 시간에는 밝은 옷을 챙기라고 안내한다', () {
      final report = WeatherReport.fromOpenMeteo(
        _forecast(temperature: 10, apparent: 10, code: 0, isDay: 0),
      )!;
      expect(WeatherAdvisory.buildWeatherSpeech(report),
          contains('어두운 시간이에요. 밝은 색 옷이나 반사 장구를 챙기세요.'));
    });

    test('값이 거의 없는 리포트도 예외 없이 멘트를 만든다', () {
      expect(
        WeatherAdvisory.buildWeatherSpeech(const WeatherReport()),
        '날씨 정보를 가져오지 못했어요.',
      );
      final onlyTemp = WeatherAdvisory.buildWeatherSpeech(
        const WeatherReport(temperatureC: 20),
      );
      expect(onlyTemp, contains('지금 이 지역 기온은 20도입니다.'));
    });
  });
}
