// A learner's levels must come back after the phone forgot them (user report 2026-11-28/29).
// This runs the REAL path (ApiService -> Dio -> parse -> ProgressNotifier -> Hive) against a fake
// server that answers with the same shapes the live server sends. On the live server that learner
// had 22 results, most of them under 60 %, and /student/era-progress listed only the two boss
// levels (it counts 60 % and up). The game itself counts any finished level, so the map must come
// back from the results.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chronoquest/core/dio_client.dart';
import 'package:chronoquest/providers/progress_provider.dart';
import 'package:chronoquest/services/storage_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

class _FakeServer implements HttpClientAdapter {
  _FakeServer(this.routes);
  final Map<String, Object Function()> routes;
  final List<String> asked = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    asked.add(options.path);
    final make = routes[options.path];
    if (make == null) return ResponseBody.fromString('{}', 404, headers: {});
    return ResponseBody.fromString(jsonEncode(make()), 200, headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _result(String era, int level, int pct, {String type = 'pre_test'}) => {
      '_id': '6740${era.hashCode.abs() % 1000}${level}abcdef0123456',
      'studentId': '674000000000000000000001',
      'studentName': 'Yuan Wilson Fuerte',
      'classCode': 'JJQDYE',
      'schoolYear': '2026-2027',
      'teacherId': '674000000000000000000002',
      'era': era,
      'level': level,
      'type': type,
      'testDate': '2026-11-28T09:30:00.000Z',
      'answers': [],
      'correctAnswersCount': (pct / 10).round(),
      'totalQuestions': 10,
      'score': (pct / 10).round(),
      'percentage': pct,
      'timeTakenTotal': 95,
      'questionSnapshots': [
        {
          '_id': '674000000000000000000099',
          'questionId': 'pre_1_1',
          'questionText': 'Sino ang ...?',
          'studentAnswer': 'A',
          'correctAnswer': 'B',
          'isCorrect': false,
          'timeTaken': 7,
        }
      ],
      'createdAt': '2026-11-28T09:30:01.000Z',
      'updatedAt': '2026-11-28T09:30:01.000Z',
      '__v': 0,
    };

Map<String, dynamic> _era(String era, List<int> done, {bool complete = false}) => {
      'era': era,
      'completedLevels': done,
      'highestLevel': done.isEmpty ? 0 : done.reduce((a, b) => a > b ? a : b),
      'isComplete': complete,
      'postTestScore': null,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dir = Directory.systemTemp.createTempSync('chronoquest_real_shape_').path;

  setUpAll(() async {
    Hive.init(dir);
    await Hive.openBox('chronoquest');
  });

  tearDownAll(() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await Hive.close();
    try {
      Directory(dir).deleteSync(recursive: true);
    } catch (_) {}
  });

  setUp(() async => StorageService.appBox.clear());

  test('the 22 results of the live learner bring back every level that has a result', () async {
    final results = <Map<String, dynamic>>[
      _result('pre-colonial', 1, 20),
      for (var l = 1; l <= 9; l++) _result('pre-colonial', l, 10 + l * 3),
      _result('pre-colonial', 10, 92, type: 'post_test'),
      for (var l = 1; l <= 4; l++) _result('spanish', l, 10 + l * 5),
      _result('spanish', 5, 79, type: 'post_test'),
      for (var l = 1; l <= 6; l++) _result('nationalism', l, 10 + l * 6),
    ];
    final server = _FakeServer({
      '/student/era-progress': () => {
            'success': true,
            'message': 'OK',
            'data': {
              'progress': [
                _era('pre-colonial', [10]),
                _era('spanish', [5]),
                _era('nationalism', []),
                _era('american', []),
                _era('ww2', []),
                _era('modern', []),
              ],
              'unlocked': {'pre-colonial': true, 'spanish': false},
            },
          },
      '/student/results': () => {'success': true, 'message': 'OK', 'data': results},
    });
    DioClient.instance.interceptors.clear();
    DioClient.instance.httpClientAdapter = server;

    final notifier = ProgressNotifier(); // the real API calls
    await notifier.loadProgress();

    expect(server.asked, containsAll(['/student/era-progress', '/student/results']));
    expect(notifier.state.error, isNull);
    final pre = StorageService.getCompletedLevels('pre-colonial');
    expect(pre.keys.toSet(), {1, 2, 3, 4, 5, 6, 7, 8, 9, 10});
    expect(pre[10], 3, reason: '92 % on the boss is three stars');
    expect(pre[1], 1, reason: 'a low score is still one star, as the game saves it');
    expect(StorageService.getCompletedLevels('spanish').keys.toSet(), {1, 2, 3, 4, 5});
    expect(StorageService.getCompletedLevels('nationalism').keys.toSet(), {1, 2, 3, 4, 5, 6});
    // The profile and the book shelf now agree with the level map.
    expect(notifier.getEraProgress('pre-colonial').levelsCompleted, 10);
    expect(notifier.getEraProgress('pre-colonial').bossDefeated, isTrue);
  });

  test('a learner whose results are all under 60 % (the server list is empty) still gets the map back', () async {
    final server = _FakeServer({
      '/student/era-progress': () => {
            'success': true,
            'data': {
              'progress': [for (final e in ['pre-colonial', 'spanish', 'nationalism', 'american', 'ww2', 'modern']) _era(e, [])],
              'unlocked': {'pre-colonial': true},
            },
          },
      '/student/results': () => {
            'success': true,
            'data': [for (var l = 1; l <= 3; l++) _result('pre-colonial', l, 30)],
          },
    });
    DioClient.instance.interceptors.clear();
    DioClient.instance.httpClientAdapter = server;

    final notifier = ProgressNotifier();
    await notifier.loadProgress();

    expect(StorageService.getCompletedLevels('pre-colonial').keys.toSet(), {1, 2, 3});
  });

  test('a brand-new learner (no results anywhere) stays at the start and nothing breaks', () async {
    final server = _FakeServer({
      '/student/era-progress': () => {
            'success': true,
            'data': {
              'progress': [for (final e in ['pre-colonial', 'spanish', 'nationalism', 'american', 'ww2', 'modern']) _era(e, [])],
              'unlocked': {'pre-colonial': true},
            },
          },
      '/student/results': () => {'success': true, 'data': []},
    });
    DioClient.instance.interceptors.clear();
    DioClient.instance.httpClientAdapter = server;

    final notifier = ProgressNotifier();
    await notifier.loadProgress();

    expect(notifier.state.error, isNull);
    expect(StorageService.getCompletedLevels('pre-colonial'), isEmpty);
  });
}
