import 'dart:convert';
import 'dart:io';

/// Open-Meteo에서 받아온 현재 지역 날씨 스냅샷.
class WeatherReport {
  /// 기온(°C).
  final double? temperatureC;

  /// 체감 온도(°C).
  final double? apparentC;

  /// WMO 날씨 코드.
  final int? weatherCode;

  /// 풍속(m/s).
  final double? windMps;

  /// 순간 풍속(m/s).
  final double? gustMps;

  /// 현재 강수량(mm).
  final double? precipitationMm;

  /// 상대 습도(%).
  final int? humidity;

  /// 자외선 지수(UV).
  final double? uvIndex;

  /// 초미세먼지 농도(µg/m³). 대기질 API 실패 시 null.
  final double? pm25;

  /// 낮 여부.
  final bool? isDay;

  const WeatherReport({
    this.temperatureC,
    this.apparentC,
    this.weatherCode,
    this.windMps,
    this.gustMps,
    this.precipitationMm,
    this.humidity,
    this.uvIndex,
    this.pm25,
    this.isDay,
  });

  /// Open-Meteo `forecast` 응답과 선택적 `air-quality` 응답을 파싱한다.
  /// 날씨 응답에 쓸 수 있는 값이 없으면 null.
  static WeatherReport? fromOpenMeteo(
    Map<String, dynamic>? forecast, {
    Map<String, dynamic>? air,
  }) {
    if (forecast == null) return null;
    final current = forecast['current'];
    if (current is! Map) return null;
    final map = Map<String, dynamic>.from(current);

    final temperature = _asDouble(map['temperature_2m']);
    final code = _asInt(map['weather_code']);
    if (temperature == null && code == null) return null;

    final isDayRaw = _asInt(map['is_day']);
    final hourly = forecast['hourly'];
    final uv = hourly is Map ? _uvNow(hourly, map['time']) : null;

    double? pm25;
    if (air != null) {
      final airCurrent = air['current'];
      if (airCurrent is Map) {
        pm25 = _asDouble(airCurrent['pm2_5']);
      }
    }

    return WeatherReport(
      temperatureC: temperature,
      apparentC: _asDouble(map['apparent_temperature']),
      weatherCode: code,
      windMps: _asDouble(map['wind_speed_10m']),
      gustMps: _asDouble(map['wind_gusts_10m']),
      precipitationMm: _asDouble(map['precipitation']),
      humidity: _asInt(map['relative_humidity_2m']),
      uvIndex: uv,
      pm25: pm25,
      isDay: isDayRaw == null ? null : isDayRaw != 0,
    );
  }

  /// 현재 시각(`2026-12-25T11:45`)과 같은 시각대의 hourly uv_index 값을 고른다.
  static double? _uvNow(Map hourly, Object? currentTime) {
    if (currentTime is! String || currentTime.length < 13) return null;
    final prefix = currentTime.substring(0, 13); // yyyy-MM-ddTHH
    final times = hourly['time'];
    final values = hourly['uv_index'];
    if (times is! List || values is! List) return null;
    for (var i = 0; i < times.length && i < values.length; i++) {
      final t = times[i];
      if (t is String && t.startsWith(prefix)) {
        return _asDouble(values[i]);
      }
    }
    return null;
  }

  static double? _asDouble(Object? v) {
    if (v is num) return v.isFinite ? v.toDouble() : null;
    if (v is String) return double.tryParse(v);
    return null;
  }

  static int? _asInt(Object? v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }
}

/// Open-Meteo 무료 공개 API(키 없음)로 현재 위치 날씨를 조회한다.
class WeatherService {
  WeatherService({HttpClient Function()? clientFactory})
      : _clientFactory = clientFactory ?? HttpClient.new;

  final HttpClient Function() _clientFactory;

  /// 네트워크 지연·오프라인에서도 달리기 시작이 막히지 않도록 짧은 타임아웃을 쓴다.
  static const Duration defaultTimeout = Duration(milliseconds: 3500);

  /// 예보 API 주소. `wind_speed_unit=ms`로 풍속을 m/s로 받는다.
  static Uri forecastUri(double lat, double lon) {
    return Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lat.toStringAsFixed(5),
      'longitude': lon.toStringAsFixed(5),
      'current': 'temperature_2m,apparent_temperature,relative_humidity_2m,'
          'precipitation,weather_code,wind_speed_10m,wind_gusts_10m,is_day',
      'hourly': 'uv_index',
      'wind_speed_unit': 'ms',
      'timezone': 'auto',
      'forecast_days': '1',
    });
  }

  /// 대기질(초미세먼지) API 주소.
  static Uri airQualityUri(double lat, double lon) {
    return Uri.https('air-quality-api.open-meteo.com', '/v1/air-quality', {
      'latitude': lat.toStringAsFixed(5),
      'longitude': lon.toStringAsFixed(5),
      'current': 'pm2_5,pm10',
      'timezone': 'auto',
    });
  }

  /// 날씨와 대기질을 동시에 조회한다. 실패·타임아웃이면 null.
  Future<WeatherReport?> fetch(
    double lat,
    double lon, {
    Duration timeout = defaultTimeout,
  }) async {
    try {
      final results = await Future.wait<Map<String, dynamic>?>([
        _tryGetJson(forecastUri(lat, lon), timeout),
        _tryGetJson(airQualityUri(lat, lon), timeout),
      ]).timeout(
        timeout + const Duration(milliseconds: 400),
        onTimeout: () => <Map<String, dynamic>?>[null, null],
      );
      return WeatherReport.fromOpenMeteo(results[0], air: results[1]);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _tryGetJson(Uri uri, Duration timeout) async {
    final client = _clientFactory()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(timeout);
      final body =
          await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// 날씨 스냅샷을 한국어 음성 안내 멘트로 바꾼다.
class WeatherAdvisory {
  WeatherAdvisory._();

  static const Map<int, String> _conditions = {
    0: '맑음',
    1: '대체로 맑음',
    2: '구름 조금',
    3: '흐림',
    45: '안개',
    48: '짙은 안개',
    51: '약한 이슬비',
    53: '이슬비',
    55: '제법 많은 이슬비',
    56: '어는 이슬비',
    57: '어는 이슬비',
    61: '약한 비',
    63: '비',
    65: '강한 비',
    66: '어는 비',
    67: '어는 비',
    71: '약한 눈',
    73: '눈',
    75: '강한 눈',
    77: '눈알갱이',
    80: '약한 소나기',
    81: '소나기',
    82: '강한 소나기',
    85: '소낙눈',
    86: '강한 소낙눈',
    95: '천둥번개',
    96: '우박 동반 뇌우',
    99: '강한 우박 동반 뇌우',
  };

  /// WMO 날씨 코드를 한국어 상태 이름으로 바꾼다. 모르면 null.
  static String? conditionLabel(int? code) {
    if (code == null) return null;
    return _conditions[code];
  }

  /// 기온을 "영하 3도" / "12도"처럼 읽는 문장으로 바꾼다.
  static String formatCelsius(double celsius) {
    final v = celsius.round();
    if (v < 0) return '영하 ${-v}도';
    return '$v도';
  }

  static bool _isRain(int? code) {
    if (code == null) return false;
    return (code >= 51 && code <= 67) || (code >= 80 && code <= 82);
  }

  static bool _isSnow(int? code) {
    if (code == null) return false;
    return (code >= 71 && code <= 77) || code == 85 || code == 86;
  }

  /// 러닝 주의사항 멘트 목록. 위험도가 큰 순서대로 들어 있다.
  static List<String> cautions(WeatherReport report) {
    final out = <String>[];
    final code = report.weatherCode;
    final temp = report.apparentC ?? report.temperatureC;
    final wind = report.windMps;
    final gust = report.gustMps;
    final precip = report.precipitationMm ?? 0;

    if (code != null && code >= 95) {
      out.add('천둥번개가 예상돼요. 위험하면 실내 러닝으로 바꾸고, 야외라면 나무나 전신주를 피하세요.');
    }
    if (_isSnow(code)) {
      out.add('눈이 와요. 빙판길 미끄럼에 주의하고 보폭을 짧게 가져가세요.');
    } else if (_isRain(code) || precip >= 0.2) {
      out.add('비가 와요. 미끄럼에 주의하고 방수 신발과 겉옷을 챙기세요.');
    }
    if (code == 45 || code == 48) {
      out.add('안개가 짙어요. 밝은 색 옷을 입고 차량에 주의하세요.');
    }
    if (temp != null && temp >= 31) {
      out.add(temp >= 33
          ? '폭염 수준이에요. 한낮 직사광선을 피하고 물을 자주 마시며 페이스를 낮추세요.'
          : '기온이 높아요. 탈수를 막기 위해 물을 자주 마시고 그늘을 활용하세요.');
    }
    if (temp != null && temp <= -5) {
      out.add(temp <= -15
          ? '한파 수준이에요. 피부 노출을 줄이고 짧게 나눠 뛰는 게 좋아요.'
          : '체감 온도가 낮아요. 장갑과 귀마개를 챙기고 충분히 몸을 풀어 주세요.');
    }
    if ((wind != null && wind >= 8) || (gust != null && gust >= 12)) {
      out.add('바람이 강해요. 맞바람 구간에서는 페이스를 조금 낮추세요.');
    }
    final uv = report.uvIndex;
    if (uv != null && uv >= 6) {
      out.add('자외선이 강해요. 모자와 선크림을 챙기세요.');
    }
    final pm = report.pm25;
    if (pm != null && pm > 35) {
      out.add(pm > 75
          ? '초미세먼지가 매우 나빠요. 야외 러닝은 짧게 줄이고 마스크를 챙기세요.'
          : '초미세먼지가 나빠요. 강도 높은 러닝은 피하고 호흡이 힘들면 멈추세요.');
    }
    if (report.isDay == false) {
      out.add('어두운 시간이에요. 밝은 색 옷이나 반사 장구를 챙기세요.');
    }
    return out;
  }

  /// 시작 시 읽을 날씨 멘트. 예:
  /// "지금 이 지역 날씨는 맑음, 기온은 3도입니다. 바람은 초속 2미터입니다. 러닝하기 좋아요."
  /// 주의사항은 길어지지 않도록 최대 2개만 읽는다.
  static String buildWeatherSpeech(WeatherReport report) {
    final parts = <String>[];
    final cond = conditionLabel(report.weatherCode);
    final temp = report.temperatureC;
    final feel = report.apparentC;

    if (cond == null && temp == null) {
      return '날씨 정보를 가져오지 못했어요.';
    }

    final head = StringBuffer();
    if (cond != null) {
      head.write('지금 이 지역 날씨는 $cond');
      if (temp != null) head.write(', 기온은 ${formatCelsius(temp)}');
    } else {
      head.write('지금 이 지역 기온은 ${formatCelsius(temp!)}');
    }
    final tempDiff = (temp != null && feel != null) ? (feel - temp).abs() : 0.0;
    if (feel != null && tempDiff >= 3) {
      head.write(', 체감 온도는 ${formatCelsius(feel)}');
    }
    head.write('입니다.');
    parts.add(head.toString());

    final wind = report.windMps;
    if (wind != null && wind >= 3.0) {
      final gust = report.gustMps;
      final gustText =
          gust != null && gust >= 10 ? ', 순간 풍속은 초속 ${gust.round()}미터' : '';
      parts.add('바람은 초속 ${wind.round()}미터$gustText입니다.');
    }

    final list = cautions(report);
    if (list.isEmpty) {
      final temp2 = report.apparentC ?? report.temperatureC;
      final badWeather = _isRain(report.weatherCode) ||
          _isSnow(report.weatherCode) ||
          (report.weatherCode ?? 0) >= 95;
      if (!badWeather && temp2 != null && temp2 >= 5 && temp2 <= 27) {
        parts.add('러닝하기 좋은 날씨예요.');
      }
    } else {
      parts.addAll(list.take(2));
    }
    return parts.join(' ');
  }
}
