import 'package:intl/intl.dart';
import 'package:xml/xml.dart';

import '../models/run_data.dart';

/// GPX 파일을 읽지 못했을 때 사용자에게 보여 줄 메시지를 담은 예외.
class GpxParseException implements Exception {
  final String message;

  const GpxParseException(this.message);

  @override
  String toString() => message;
}

/// GPX 1.0/1.1 텍스트를 [RunData]로 변환한다.
class GpxParser {
  GpxParser._();

  static final RegExp _datePrefix = RegExp(r'^\d{4}[.\-/]\d{1,2}[.\-/]\d{1,2}');

  /// [content]는 GPX XML 문자열, [fileName]은 제목이 없을 때 대체용 파일 이름.
  static RunData parse(String content, {String? fileName}) {
    final text = content.replaceFirst('\uFEFF', '').trim();
    if (text.isEmpty) {
      throw const GpxParseException('GPX 파일이 비어 있습니다.');
    }

    XmlDocument document;
    try {
      document = XmlDocument.parse(text);
    } on XmlException {
      throw const GpxParseException('GPX 형식이 올바르지 않습니다.');
    }

    final root = document.rootElement;
    if (root.name.local.toLowerCase() != 'gpx') {
      throw const GpxParseException('GPX 파일이 아닙니다.');
    }

    final points = <RunPoint>[];
    for (final element in root.descendants.whereType<XmlElement>()) {
      if (element.name.local != 'trkpt') continue;
      final lat = double.tryParse((element.getAttribute('lat') ?? '').trim());
      final lon = double.tryParse((element.getAttribute('lon') ?? '').trim());
      if (lat == null || lon == null) continue;
      if (lat.abs() > 90 || lon.abs() > 180) continue;

      var ele = 0.0;
      DateTime? time;
      int? hr;
      int? cadence;

      for (final child in element.childElements) {
        switch (child.name.local) {
          case 'ele':
            ele = double.tryParse(child.innerText.trim()) ?? ele;
            break;
          case 'time':
            time = DateTime.tryParse(child.innerText.trim());
            break;
          case 'extensions':
            for (final ext in child.descendants.whereType<XmlElement>()) {
              final name = ext.name.local.toLowerCase();
              if (name == 'hr' && hr == null) {
                hr = int.tryParse(double.tryParse(ext.innerText.trim())?.round().toString() ?? '');
              } else if ((name == 'cad' || name == 'cadence') && cadence == null) {
                cadence = int.tryParse(
                  double.tryParse(ext.innerText.trim())?.round().toString() ?? '',
                );
              }
            }
            break;
        }
      }

      points.add(
        RunPoint(
          lat: lat,
          lon: lon,
          ele: ele,
          time: time?.toLocal(),
          hr: hr,
          cadence: cadence,
        ),
      );
    }

    if (points.length < 2) {
      throw const GpxParseException('GPX에 경로 포인트가 부족합니다.');
    }

    String? metaName;
    String? trackName;
    DateTime? metaTime;
    for (final child in root.childElements) {
      final name = child.name.local;
      if (name == 'metadata') {
        for (final item in child.childElements) {
          if (item.name.local == 'name') metaName = item.innerText.trim();
          if (item.name.local == 'time') metaTime = DateTime.tryParse(item.innerText.trim());
        }
      } else if (name == 'trk') {
        for (final item in child.childElements) {
          if (item.name.local == 'name' && trackName == null) {
            trackName = item.innerText.trim();
          }
        }
      }
    }

    final creator = _cleanCreator(root.getAttribute('creator'));
    final rawTitle = _firstNonEmpty([metaName, trackName, _fileNameStem(fileName), '러닝 기록']);

    final startTime = points.firstWhere(
      (p) => p.time != null,
      orElse: () => RunPoint(lat: points.first.lat, lon: points.first.lon, time: metaTime?.toLocal()),
    ).time;

    var title = rawTitle;
    if (startTime != null && !_datePrefix.hasMatch(title)) {
      title = '${DateFormat('yyyy.MM.dd').format(startTime)} $title';
    }

    return RunData.build(
      points: points,
      title: title,
      device: creator.isEmpty ? 'GPX' : creator,
    );
  }

  static String _cleanCreator(String? creator) {
    var value = (creator ?? '').trim();
    if (value.isEmpty) return '';
    if (value.startsWith('http://') || value.startsWith('https://')) {
      // 일부 앱은 creator에 URL을 넣는다. 도메인만 짧게 남긴다.
      value = value.replaceFirst(RegExp(r'^https?://'), '').split('/').first;
    }
    if (value.length > 40) value = value.substring(0, 40).trim();
    return value;
  }

  static String _fileNameStem(String? fileName) {
    if (fileName == null) return '';
    var name = fileName.split(RegExp(r'[/\\]')).last.trim();
    name = name.replaceFirst(RegExp(r'\.gpx$', caseSensitive: false), '');
    name = name.replaceAll('_', ' ').replaceAll('-', ' ').trim();
    return name;
  }

  static String _firstNonEmpty(List<String?> values) {
    for (final value in values) {
      if (value != null && value.trim().isNotEmpty) return value.trim();
    }
    return '러닝 기록';
  }
}
