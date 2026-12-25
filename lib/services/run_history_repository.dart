import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/run_data.dart';
import '../models/run_record.dart';

/// 앱 문서 폴더를 돌려주는 함수. 테스트에서는 임시 폴더를 주입한다.
typedef DirectoryProvider = Future<Directory> Function();

/// JSON 파일에 쓰는 함수. 테스트에서는 메모리 저장으로 대체할 수 있다.
typedef JsonFileWriter = Future<void> Function(File file, String content);

Future<void> writeJsonFile(File file, String content) =>
    file.writeAsString(content, flush: true);

/// 누적 활동 기록을 앱 문서 폴더의 JSON 파일(`activity/run_history.json`)에
/// 영구 저장하는 저장소 (v1.6.0).
class RunHistoryRepository {
  RunHistoryRepository({
    DirectoryProvider? directoryProvider,
    JsonFileWriter? writer,
    this.fileName = 'run_history.json',
  })  : _directoryProvider =
            directoryProvider ?? getApplicationDocumentsDirectory,
        _writer = writer ?? writeJsonFile;

  final DirectoryProvider _directoryProvider;
  final JsonFileWriter _writer;
  final String fileName;

  List<RunRecord> _records = <RunRecord>[];
  bool _loaded = false;
  File? _cachedFile;

  /// 최신 활동이 먼저 오도록 정렬된 기록 목록.
  List<RunRecord> get records => List<RunRecord>.unmodifiable(_records);

  bool get isLoaded => _loaded;

  Future<File> _file() async {
    final cached = _cachedFile;
    if (cached != null) return cached;
    final dir = await _directoryProvider();
    final activityDir = Directory('${dir.path}/activity');
    if (!await activityDir.exists()) {
      await activityDir.create(recursive: true);
    }
    final file = File('${activityDir.path}/$fileName');
    _cachedFile = file;
    return file;
  }

  /// 파일에서 기록을 읽는다. 파일이 없거나 내용이 깨졌으면 빈 목록으로 시작한다.
  Future<List<RunRecord>> load() async {
    try {
      final file = await _file();
      if (await file.exists()) {
        final raw = await file.readAsString();
        if (raw.trim().isNotEmpty) {
          final decoded = jsonDecode(raw);
          final list = decoded is Map ? decoded['runs'] : decoded;
          if (list is List) {
            final parsed = <RunRecord>[];
            for (final item in list) {
              if (item is! Map) continue;
              final record =
                  RunRecord.fromJson(Map<String, dynamic>.from(item));
              if (record != null) parsed.add(record);
            }
            _records = parsed;
          } else {
            _records = <RunRecord>[];
          }
        } else {
          _records = <RunRecord>[];
        }
      } else {
        _records = <RunRecord>[];
      }
    } catch (_) {
      _records = <RunRecord>[];
    }
    _sort();
    _loaded = true;
    return records;
  }

  Future<void> _persist() async {
    final file = await _file();
    final payload = <String, dynamic>{
      'version': 1,
      'runs': _records.map((r) => r.toJson()).toList(),
    };
    await _writer(file, jsonEncode(payload));
  }

  void _sort() {
    _records.sort((a, b) => b.activityTime.compareTo(a.activityTime));
  }

  /// [data]를 활동 기록으로 저장한다. [title]이 없으면 `금요일 오후 러닝` 같은 기본 제목을 쓴다.
  Future<RunRecord> addRun(
    RunData data, {
    String? title,
    DateTime? createdAt,
  }) async {
    if (!_loaded) await load();
    final record = RunRecord.fromRunData(
      data,
      title: title,
      createdAt: createdAt,
    );
    var id = record.id;
    var suffix = 2;
    while (_records.any((r) => r.id == id)) {
      id = '${record.id}-${suffix++}';
    }
    final stored = id == record.id ? record : record.copyWith(id: id);
    _records.add(stored);
    _sort();
    await _persist();
    return stored;
  }

  /// 기록 제목을 바꾸고 저장한다. 해당 기록이 없으면 false.
  Future<bool> updateTitle(String id, String title) async {
    if (!_loaded) await load();
    final trimmed = title.trim();
    if (trimmed.isEmpty) return false;
    final index = _records.indexWhere((r) => r.id == id);
    if (index < 0) return false;
    _records[index] = _records[index].copyWith(title: trimmed);
    await _persist();
    return true;
  }

  /// 기록을 삭제하고 저장한다. 해당 기록이 없으면 false.
  Future<bool> remove(String id) async {
    if (!_loaded) await load();
    final before = _records.length;
    _records.removeWhere((r) => r.id == id);
    if (_records.length == before) return false;
    await _persist();
    return true;
  }

  /// id 로 기록을 찾는다.
  RunRecord? findById(String id) {
    for (final r in _records) {
      if (r.id == id) return r;
    }
    return null;
  }
}
