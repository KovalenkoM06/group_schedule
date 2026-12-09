import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:group_schedule/group_schedule.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  var repository = AsyncRepository<Lesson>(
    operationDelay: const Duration(milliseconds: 5),
  );
  var sampleLessons = <Lesson>[];

  setUp(() {
    Lesson.clearCache();
    sampleLessons = parseValidLessons(rawScheduleInput).take(3).toList();
    repository = AsyncRepository<Lesson>(
      operationDelay: const Duration(milliseconds: 5),
    );
  });

  group('AsyncRepository та обробка Future', () {
    test('save та load повертають збережене заняття за його id', () async {
      final first = sampleLessons.first;
      await repository.save(first);

      await expectLater(repository.load(first.id), completion(equals(first)));
    });

    test('load повертає null для відсутнього ідентифікатора', () async {
      await expectLater(repository.load('неіснуючий_id'), completion(isNull));
    });

    test('saveAll та delete коректно оновлюють перелік у loadAll', () async {
      await repository.saveAll(sampleLessons);
      final removed = await repository.delete(sampleLessons[1].id);

      expect(removed, isTrue);
      await expectLater(
        repository.loadAll(),
        completion(equals(<Lesson>[sampleLessons[0], sampleLessons[2]])),
      );
    });

    test(
      'simulateDelayedLessonLoad завершується помилкою StateError при збої',
      () async {
        await expectLater(
          simulateDelayedLessonLoad(
            sampleLessons.first,
            delay: const Duration(milliseconds: 5),
            shouldFail: true,
          ),
          throwsA(isA<StateError>()),
        );
      },
    );

    test('benchmarkScheduleIsolate повертає однакові дайджести і не змінює глобальну змінну', () async {
      final result = await benchmarkScheduleIsolate(
        sampleLessons,
        iterations: 500,
      );

      expect(result.digestsMatch, isTrue);
      expect(result.mainDigest, equals(result.workerDigest));
      expect(result.globalBefore, equals(100));
      expect(result.globalInsideWorker, equals(777));
      expect(result.globalAfterInMain, equals(100));
    });
  });

  group('Потоки Stream, порядок подій та буферизація', () {
    test('watchAll видає заняття у точному порядку їх додавання', () async {
      await repository.saveAll(sampleLessons);

      await expectLater(
        repository.watchAll(interval: const Duration(milliseconds: 5)),
        emitsInOrder(<Object>[
          sampleLessons[0],
          sampleLessons[1],
          sampleLessons[2],
          emitsDone,
        ]),
      );
    });

    test('генератор watchAll працює ліниво і не стартує до підписки', () async {
      await repository.save(sampleLessons.first);
      var bodyExecuted = false;

      final stream = repository.watchAll(
        interval: const Duration(milliseconds: 5),
        onStarted: () => bodyExecuted = true,
      );

      expect(bodyExecuted, isFalse);
      await expectLater(
        stream,
        emitsInOrder(<Object>[sampleLessons.first, emitsDone]),
      );
      expect(bodyExecuted, isTrue);
    });

    test('watchAll із failAtIndex видає подію, помилку StateError та наступний елемент', () async {
      await repository.saveAll(sampleLessons);

      await expectLater(
        repository.watchAll(
          interval: const Duration(milliseconds: 5),
          failAtIndex: 1,
        ),
        emitsInOrder(<Object>[
          sampleLessons[0],
          emitsError(isA<StateError>()),
          sampleLessons[2],
          emitsDone,
        ]),
      );
    });

    test(
      'конвеєр потоку та буферизація StreamController зберігають порядок подій',
      () async {
        final buffered = await demonstrateBufferedControllerListen(
          sampleLessons,
        );
        expect(
          buffered.map((e) => e.action).toList(),
          equals(<String>['ДОДАНО', 'ОНОВЛЕНО', 'ПЕРЕНЕСЕНО']),
        );

        final source = Stream<ScheduleEvent>.fromIterable(
          sampleLessons.map(
            (lesson) => ScheduleEvent(action: 'ТЕСТ', lesson: lesson),
          ),
        );
        await expectLater(
          buildScheduleEventPipeline(source, minRating: 4.8, takeCount: 2),
          emitsInOrder(<Object>[
            contains(sampleLessons[0].subject),
            contains(sampleLessons[1].subject),
            emitsDone,
          ]),
        );
      },
    );
  });

  group('JSON-серіалізація, файлове сховище та потокове читання', () {
    test('toJson та Lesson.fromJson відновлюють заняття (double перевіряється через closeTo)', () {
      final original = Lesson(
        subject: 'Програмування мовою Dart',
        teacher: 'Баличев М. Д.',
        type: 'Лекція',
        day: DayOfWeek.monday,
        startTime: DateTime(2026, 10, 19, 8, 30),
        durationMinutes: 90,
        rating: 4.9,
        room: 'І-304',
        notes: 'Взяти ноутбук',
      );

      final restored = Lesson.fromJson(original.toJson());

      expect(restored, equals(original));
      expect(restored.rating, closeTo(4.9, 1e-9));
      expect(restored.academicHours, closeTo(2.0, 1e-9));
      expect(restored.notes, equals('Взяти ноутбук'));
    });

    test('Lesson.fromJson відхиляє неіснуючу дату та невідомий день тижня', () {
      final invalidDateJson = <String, Object?>{
        'subject': 'Тест',
        'teacher': 'Викладач',
        'type': 'Лекція',
        'day': 'Понеділок',
        'startTime': '2026-13-45T08:30:00',
        'durationMinutes': 90,
        'rating': 4.5,
        'room': 'І-304',
      };
      expect(
        () => Lesson.fromJson(invalidDateJson),
        throwsA(isA<FormatException>()),
      );

      final invalidDayJson = <String, Object?>{
        ...invalidDateJson,
        'startTime': '2026-10-19T08:30:00',
        'day': 'НеіснуючийДень',
      };
      expect(
        () => Lesson.fromJson(invalidDayJson),
        throwsA(isA<FormatException>()),
      );
    });

    test('JsonScheduleStorage зберігає/читає JSON, а readScheduleCsvStream читає файл потоково', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'group_schedule_test_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final storage = JsonScheduleStorage(tempDir.path);
      await storage.saveLessons(sampleLessons);
      final loaded = await storage.loadLessons();
      expect(loaded, equals(sampleLessons));
      expect(loaded.first.rating, closeTo(sampleLessons.first.rating, 1e-9));

      final csvFile = await storage.writeSampleLargeCsv(repeats: 5);
      final summary = await readScheduleCsvStream(
        csvFile.path,
        previewLimit: 3,
      );
      expect(summary.totalLines, equals(rawScheduleInput.length * 5));
      expect(summary.validCount, equals(14 * 5));
      expect(summary.invalidCount, equals(4 * 5));
      expect(summary.preview.length, equals(3));
    });
  });

  group('REST API клієнт із MockClient (3 рівні мережевих збоїв)', () {
    test(
      'успішний GET відображає JSON у список доменних моделей Lesson',
      () async {
        Uri? requestedUri;
        final mockClient = MockClient((http.Request request) async {
          requestedUri = request.url;
          final payload = <Map<String, Object?>>[
            <String, Object?>{
              'userId': 2,
              'id': 1,
              'title': 'async patterns in dart',
              'body': 'Deep dive into Future, Stream and Isolate.',
            },
            <String, Object?>{
              'userId': 3,
              'id': 2,
              'title': 'shelf web services',
              'body': 'Routing and middleware in Dart backend.',
            },
          ];
          return http.Response(
            jsonEncode(payload),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        });

        final client = ScheduleApiClient(client: mockClient);
        final lessons = await client.fetchGuestSeminars(limit: 2);

        expect(requestedUri?.queryParameters['_limit'], equals('2'));
        expect(lessons.length, equals(2));
        expect(lessons.first.subject, contains('Async patterns in dart'));
        expect(lessons.first.teacher, equals('Гостьовий лектор #2'));
        expect(lessons.first.rating, closeTo(4.1, 1e-9));
      },
    );

    test('рівень 1: збій з\'єднання кидає ApiConnectionException', () async {
      final mockClient = MockClient((http.Request request) async {
        throw const SocketException('No route to host');
      });

      final client = ScheduleApiClient(client: mockClient);
      await expectLater(
        client.fetchGuestSeminars(limit: 2),
        throwsA(isA<ApiConnectionException>()),
      );
    });

    test('рівень 2: не-2xx статус HTTP кидає ApiStatusException', () async {
      final mockClient = MockClient(
        (http.Request request) async => http.Response('Service down', 503),
      );

      final client = ScheduleApiClient(client: mockClient);
      await expectLater(
        client.fetchGuestSeminars(limit: 2),
        throwsA(
          isA<ApiStatusException>().having(
            (e) => e.statusCode,
            'statusCode',
            503,
          ),
        ),
      );
    });

    test(
      'рівень 3: пошкоджене тіло або хибні типи кидають ApiPayloadException',
      () async {
        final badJsonClient = MockClient(
          (http.Request request) async => http.Response('not-a-json', 200),
        );
        await expectLater(
          ScheduleApiClient(client: badJsonClient).fetchGuestSeminars(limit: 1),
          throwsA(isA<ApiPayloadException>()),
        );

        final wrongSchemaClient = MockClient(
          (http.Request request) async => http.Response(
            jsonEncode(<Map<String, Object?>>[
              <String, Object?>{
                'id': 'not_int',
                'userId': 1,
                'title': 'x',
                'body': 'y',
              },
            ]),
            200,
          ),
        );
        await expectLater(
          ScheduleApiClient(client: wrongSchemaClient)
              .fetchGuestSeminars(limit: 1),
          throwsA(isA<ApiPayloadException>()),
        );
      },
    );
  });

  group('CLI-утиліта (package:args)', () {
    test('--help виводить довідку та повертає код 0', () async {
      final out = StringBuffer();
      final err = StringBuffer();

      final code = await runCli(<String>['--help'], out: out, err: err);

      expect(code, equals(0));
      expect(out.toString(), contains('list'));
      expect(out.toString(), contains('export'));
      expect(out.toString(), contains('stream'));
      expect(out.toString(), contains('fetch'));
      expect(err.toString(), isEmpty);
    });

    test(
      'export та list --from-json коректно працюють із тимчасовим каталогом',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'group_schedule_cli_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final exportOut = StringBuffer();
        final exportCode = await runCli(
          <String>['--data-dir', tempDir.path, 'export'],
          out: exportOut,
          err: StringBuffer(),
        );
        expect(exportCode, equals(0));
        expect(exportOut.toString(), contains('Збережено 14 занять'));

        final listOut = StringBuffer();
        final listCode = await runCli(
          <String>[
            '--data-dir',
            tempDir.path,
            'list',
            '--from-json',
            '--day',
            'Пн',
            '--top',
            '2',
          ],
          out: listOut,
          err: StringBuffer(),
        );
        expect(listCode, equals(0));
        expect(listOut.toString(), contains('Знайдено занять: 2'));
      },
    );

    test(
      'невідома опція пише помилку у stderr та повертає exitCodeUsage (64)',
      () async {
        final out = StringBuffer();
        final err = StringBuffer();

        final code = await runCli(
          <String>['list', '--unknown-flag'],
          out: out,
          err: err,
        );

        expect(code, equals(exitCodeUsage));
        expect(err.toString(), contains('Помилка аргументів'));
      },
    );
  });

  group('HTTP-сервіс (shelf + shelf_router)', () {
    test('GET /items підтримує фільтрацію, UTF-8 заголовок та middleware логування', () async {
      await repository.saveAll(sampleLessons);
      final logs = <String>[];
      final handler = buildScheduleHandler(repository, log: logs.add);

      final response = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/items?day=%D0%9F%D0%BD&type=%D0%9B%D0%B5%D0%BA%D1%86%D1%96%D1%8F',
          ),
        ),
      );

      expect(response.statusCode, equals(200));
      expect(
        response.headers['content-type'],
        equals('application/json; charset=utf-8'),
      );
      expect(logs, hasLength(1));
      expect(logs.first, contains('GET /items'));

      final decoded = jsonDecode(await response.readAsString());
      expect(decoded, isA<Map<String, Object?>>());
      if (decoded is Map<String, Object?>) {
        expect(decoded['count'], equals(2));
      }
    });

    test(
      'GET /items/<id> повертає 200 для існуючого id і 404 для відсутнього',
      () async {
        await repository.saveAll(sampleLessons);
        final handler = buildScheduleHandler(repository, log: (_) {});

        final encodedId = Uri.encodeComponent(sampleLessons.first.id);
        final okResponse = await handler(
          Request('GET', Uri.parse('http://localhost/items/$encodedId')),
        );
        expect(okResponse.statusCode, equals(200));
        final okBody = jsonDecode(await okResponse.readAsString());
        expect(okBody, isA<Map<String, Object?>>());
        if (okBody is Map<String, Object?>) {
          expect(okBody['subject'], equals(sampleLessons.first.subject));
        }

        final notFoundResponse = await handler(
          Request('GET', Uri.parse('http://localhost/items/missing_slot')),
        );
        expect(notFoundResponse.statusCode, equals(404));
        expect(
          notFoundResponse.headers['content-type'],
          equals('application/json; charset=utf-8'),
        );
      },
    );

    test(
      'POST /items додає валідне заняття (201) і відхиляє невалідне (400)',
      () async {
        final handler = buildScheduleHandler(repository, log: (_) {});

        final validBody = jsonEncode(<String, Object?>{
          'subject': 'Хмарні технології',
          'teacher': 'Коваленко М. В.',
          'type': 'Лекція',
          'day': 'Субота',
          'startTime': '2026-10-24T10:00:00',
          'durationMinutes': 90,
          'rating': 4.8,
          'room': 'І-305',
        });
        final created = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/items'),
            body: validBody,
            headers: jsonUtf8Headers,
          ),
        );
        expect(created.statusCode, equals(201));
        expect((await repository.loadAll()).length, equals(1));

        final invalidJsonResponse = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/items'),
            body: '{broken',
            headers: jsonUtf8Headers,
          ),
        );
        expect(invalidJsonResponse.statusCode, equals(400));

        final invalidDomainResponse = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/items'),
            body: jsonEncode(<String, Object?>{
              'subject': 'Тест',
              'teacher': 'Викладач',
              'type': 'НевідомийТип',
              'day': 'Понеділок',
              'startTime': '2026-10-19T08:30:00',
              'durationMinutes': 90,
              'rating': 4.5,
              'room': 'BAD_ROOM',
            }),
            headers: jsonUtf8Headers,
          ),
        );
        expect(invalidDomainResponse.statusCode, equals(400));
      },
    );
  });
}
