import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/run_challenge.dart';
import 'run_history_repository.dart';

/// 획득한 스탬프와 챌린지 참여 상태를 앱 문서 폴더의 JSON(`activity/challenges.json`)에
/// 영구 저장하는 저장소 (v1.6.0).
class ChallengeRepository {
  ChallengeRepository({
    DirectoryProvider? directoryProvider,
    JsonFileWriter? writer,
    this.fileName = 'challenges.json',
  })  : _directoryProvider =
            directoryProvider ?? getApplicationDocumentsDirectory,
        _writer = writer ?? writeJsonFile;

  final DirectoryProvider _directoryProvider;
  final JsonFileWriter _writer;
  final String fileName;

  List<RunStamp> _stamps = <RunStamp>[];
  final Set<String> _joined = <String>{};
  bool _loaded = false;
  File? _cachedFile;

  /// 획득한 스탬프 (최신순).
  List<RunStamp> get stamps => List<RunStamp>.unmodifiable(_stamps);

  Set<String> get joinedIds => Set<String>.unmodifiable(_joined);

  bool get isLoaded => _loaded;

  bool isJoined(String uniqueId) => _joined.contains(uniqueId);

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

  Future<void> load() async {
    try {
      final file = await _file();
      if (await file.exists()) {
        final raw = await file.readAsString();
        if (raw.trim().isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            final rawStamps = decoded['stamps'];
            final parsed = <RunStamp>[];
            if (rawStamps is List) {
              for (final item in rawStamps) {
                if (item is! Map) continue;
                final stamp = RunStamp.fromJson(Map<String, dynamic>.from(item));
                if (stamp != null) parsed.add(stamp);
              }
            }
            _stamps = parsed;
            _joined
              ..clear()
              ..addAll(
                (decoded['joined'] is List ? decoded['joined'] as List : const [])
                    .whereType<String>(),
              );
          }
        }
      }
    } catch (_) {
      // 파일이 깨졌으면 빈 상태로 시작한다.
    }
    _sort();
    _loaded = true;
  }

  void _sort() {
    _stamps.sort((a, b) => b.earnedAt.compareTo(a.earnedAt));
  }

  Future<void> _persist() async {
    final file = await _file();
    final payload = <String, dynamic>{
      'version': 1,
      'joined': _joined.toList(),
      'stamps': _stamps.map((s) => s.toJson()).toList(),
    };
    await _writer(file, jsonEncode(payload));
  }

  /// 새 스탬프를 추가한다. 이미 있는 id 는 건너뛴다. 실제로 추가된 스탬프를 돌려준다.
  Future<List<RunStamp>> addStamps(Iterable<RunStamp> stamps) async {
    if (!_loaded) await load();
    final existing = _stamps.map((s) => s.id).toSet();
    final added = <RunStamp>[];
    for (final s in stamps) {
      if (existing.contains(s.id)) continue;
      existing.add(s.id);
      _stamps.add(s);
      added.add(s);
    }
    if (added.isNotEmpty) {
      _sort();
      await _persist();
    }
    return added;
  }

  /// 여러 챌린지의 참여 상태를 한 번에 켠다. 새로 참여 처리된 개수를 돌려준다.
  /// (v1.7.0: 기록으로 목표를 달성한 챌린지 자동 참여)
  Future<int> joinAll(Iterable<String> uniqueIds) async {
    if (!_loaded) await load();
    var added = 0;
    for (final id in uniqueIds) {
      if (_joined.add(id)) added++;
    }
    if (added > 0) await _persist();
    return added;
  }

  /// 챌린지 참여 상태를 켜고 끈다. 켜졌으면 true.
  Future<bool> toggleJoin(String uniqueId) async {
    if (!_loaded) await load();
    final joined = !_joined.contains(uniqueId);
    if (joined) {
      _joined.add(uniqueId);
    } else {
      _joined.remove(uniqueId);
    }
    await _persist();
    return joined;
  }
}
