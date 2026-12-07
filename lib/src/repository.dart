/// Сховища даних, асинхронна обробка, потоки подій та ізольовані обчислення.
library;

import 'dart:async';
import 'dart:isolate';

import 'models.dart';

/// Глобальна змінна для демонстрації ізольованості пам'яті в `Isolate.run`.
int globalIsolateProbe = 100;

/// Узагальнене сховище сутностей предметної області з обмеженням типу [Identifiable].
class Repository<T extends Identifiable> {
  final Map<String, T> _items = <String, T>{};

  /// Додає або оновлює сутність [item] у сховищі за її `id`.
  void add(T item) => _items[item.id] = item;

  /// Додає колекцію сутностей [items] до сховища.
  void addAll(Iterable<T> items) {
    for (final item in items) {
      add(item);
    }
  }

  /// Повертає сутність за ідентифікатором [id] або `null`, якщо її не знайдено.
  T? findById(String id) => _items[id];

  /// Відбирає сутності за умовою [test].
  Iterable<T> where(bool Function(T) test) => _items.values.where(test);

  /// Повертає незмінний список усіх збережених сутностей.
  List<T> get all => List<T>.unmodifiable(_items.values);

  /// Кількість елементів у сховищі.
  int get length => _items.length;
}

/// Асинхронне сховище сутностей предметної області, кожна операція якого повертає [Future].
class AsyncRepository<T extends Identifiable> {
  /// Створює асинхронне сховище із заданою імітацією затримки [operationDelay].
  AsyncRepository({this.operationDelay = const Duration(milliseconds: 50)});

  /// Затримка, що імітує звернення до зовнішнього джерела даних.
  final Duration operationDelay;

  final Map<String, T> _items = <String, T>{};

  /// Синхронний знімок поточної кількості елементів (для демонстрації стану до завершення [Future]).
  int get snapshotCount => _items.length;

  /// Асинхронно зберігає сутність [item] у сховищі.
  Future<void> save(T item) async {
    if (operationDelay > Duration.zero) {
      await Future<void>.delayed(operationDelay);
    }
    _items[item.id] = item;
  }

  /// Асинхронно зберігає колекцію сутностей [items] у сховищі.
  Future<void> saveAll(Iterable<T> items) async {
    for (final item in items) {
      await save(item);
    }
  }

  /// Асинхронно завантажує сутність за ідентифікатором [id] або повертає `null`.
  Future<T?> load(String id) async {
    if (operationDelay > Duration.zero) {
      await Future<void>.delayed(operationDelay);
    }
    return _items[id];
  }

  /// Асинхронно завантажує незмінний список усіх збережених сутностей.
  Future<List<T>> loadAll() async {
    if (operationDelay > Duration.zero) {
      await Future<void>.delayed(operationDelay);
    }
    return List<T>.unmodifiable(_items.values);
  }

  /// Асинхронно видаляє сутність за ідентифікатором [id] і повертає `true`, якщо її було знайдено.
  Future<bool> delete(String id) async {
    if (operationDelay > Duration.zero) {
      await Future<void>.delayed(operationDelay);
    }
    return _items.remove(id) != null;
  }

  /// Генератор `async*`, який видає сутності по одній з інтервалом [interval].
  Stream<T> watchAll({
    Duration interval = const Duration(milliseconds: 25),
    bool logStart = false,
    void Function()? onStarted,
    int? failAtIndex,
  }) async* {
    if (logStart) {
      print('  [async*] Тіло генератора watchAll() почало виконання!');
    }
    onStarted?.call();

    var index = 0;
    for (final item in _items.values) {
      await Future<void>.delayed(interval);
      if (failAtIndex != null && index == failAtIndex) {
        yield* Stream<T>.error(
          StateError('Помилка потоку на елементі #$index'),
        );
      } else {
        yield item;
      }
      index++;
    }
  }
}

/// Подія зміни стану розкладу занять групи для потокової обробки через [StreamController].
class const ScheduleEvent({
  required final String action,
  required final Lesson lesson,
}) {
  /// Ініціалізує подію зміни стану розкладу.
  this : assert(action.length > 0, 'Назва дії не може бути порожньою');

  @override
  String toString() =>
      '[$action] ${lesson.subject} (${lesson.day.shortName}, ауд. ${lesson.room})';
}

/// Демонструє помилку «забутий `await`»: повертає кількість елементів у сховищі
/// одразу після виклику `save` без очікування та після завершення [Future].
Future<({int countBeforeAwait, int countAfterAwait})> demonstrateForgottenAwait(
  Lesson sample, {
  Duration delay = const Duration(milliseconds: 30),
}) async {
  final tempRepo = AsyncRepository<Lesson>(operationDelay: delay);
  final Future<void> pendingSave = tempRepo.save(sample);
  final countBeforeAwait = tempRepo.snapshotCount;
  await pendingSave;
  final countAfterAwait = tempRepo.snapshotCount;
  return (countBeforeAwait: countBeforeAwait, countAfterAwait: countAfterAwait);
}

/// Імітує тривалу асинхронну операцію завантаження одного заняття [lesson] із затримкою [delay].
Future<Lesson> simulateDelayedLessonLoad(
  Lesson lesson, {
  Duration delay = const Duration(milliseconds: 500),
  bool shouldFail = false,
}) async {
  await Future<void>.delayed(delay);
  if (shouldFail) {
    throw StateError('Збій завантаження заняття "${lesson.subject}"');
  }
  return lesson;
}

/// Вимірює через [Stopwatch] час послідовного (`await` у циклі) та одночасного (`Future.wait`)
/// виконання трьох асинхронних операцій із затримкою [delay] (за замовчуванням 500 мс).
Future<({int sequentialMs, int parallelMs})> measureSequentialVsParallel(
  List<Lesson> lessons, {
  Duration delay = const Duration(milliseconds: 500),
}) async {
  final targets = lessons.take(3).toList();

  final sequentialWatch = Stopwatch()..start();
  for (final lesson in targets) {
    await simulateDelayedLessonLoad(lesson, delay: delay);
  }
  sequentialWatch.stop();

  final parallelWatch = Stopwatch()..start();
  await Future.wait<Lesson>(
    targets.map((lesson) => simulateDelayedLessonLoad(lesson, delay: delay)),
  );
  parallelWatch.stop();

  return (
    sequentialMs: sequentialWatch.elapsedMilliseconds,
    parallelMs: parallelWatch.elapsedMilliseconds,
  );
}

/// Порівнює обробку помилки однієї з трьох одночасних операцій через `Future.wait`
/// та через розширення `.wait` зі списку (`ParallelWaitError`).
Future<({String futureWaitInfo, String parallelWaitInfo})>
compareGroupErrorHandling(
  List<Lesson> lessons, {
  Duration delay = const Duration(milliseconds: 30),
}) async {
  var futureWaitInfo = '';
  try {
    await Future.wait<Lesson>(<Future<Lesson>>[
      simulateDelayedLessonLoad(lessons[0], delay: delay),
      simulateDelayedLessonLoad(lessons[1], delay: delay, shouldFail: true),
      simulateDelayedLessonLoad(lessons[2], delay: delay),
    ]);
  } on StateError catch (e) {
    futureWaitInfo =
        'Future.wait зловив лише перший виняток ($e), '
        'результати 2 успішних операцій втрачено';
  }

  var parallelWaitInfo = '';
  try {
    await <Future<Lesson>>[
      simulateDelayedLessonLoad(lessons[0], delay: delay),
      simulateDelayedLessonLoad(lessons[1], delay: delay, shouldFail: true),
      simulateDelayedLessonLoad(lessons[2], delay: delay),
    ].wait;
  } on ParallelWaitError<List<Lesson?>, List<AsyncError?>> catch (e) {
    final succeeded = e.values.whereType<Lesson>().length;
    final failedIndex = e.errors.indexWhere((err) => err != null);
    final errorMsg = e.errors[failedIndex]?.error;
    parallelWaitInfo =
        'ParallelWaitError зберіг $succeeded успішні результати в e.values '
        'і помилку в e.errors[$failedIndex]: ($errorMsg)';
  }

  return (futureWaitInfo: futureWaitInfo, parallelWaitInfo: parallelWaitInfo);
}

/// Відтворює неспійману асинхронну помилку й демонструє, що синхронний `try/catch`
/// навколо виклику без `await` її не перехоплює (помилку ловить лише зона `runZonedGuarded`).
Future<({bool caughtByTryCatch, String zoneError})>
demonstrateUncaughtAsyncError({
  Duration delay = const Duration(milliseconds: 20),
}) {
  final completer = Completer<({bool caughtByTryCatch, String zoneError})>();
  var caughtByTryCatch = false;

  runZonedGuarded(
    () {
      try {
        Future<void>.delayed(delay, () {
          throw StateError('Асинхронний виняток без await');
        });
      } on Object {
        caughtByTryCatch = true;
      }
    },
    (Object error, StackTrace stackTrace) {
      if (!completer.isCompleted) {
        completer.complete((
          caughtByTryCatch: caughtByTryCatch,
          zoneError: error.toString(),
        ));
      }
    },
  );

  return completer.future;
}

/// Демонструє буферизацію `StreamController` (додавання 3 подій ДО підписки)
/// та споживання потоку через `listen()` зі збереженням і явним скасуванням [StreamSubscription].
Future<List<ScheduleEvent>> demonstrateBufferedControllerListen(
  List<Lesson> lessons,
) async {
  final controller = StreamController<ScheduleEvent>();

  controller
    ..add(ScheduleEvent(action: 'ДОДАНО', lesson: lessons[0]))
    ..add(ScheduleEvent(action: 'ОНОВЛЕНО', lesson: lessons[1]))
    ..add(ScheduleEvent(action: 'ПЕРЕНЕСЕНО', lesson: lessons[2]));

  final received = <ScheduleEvent>[];
  final doneCompleter = Completer<void>();

  final StreamSubscription<ScheduleEvent> subscription = controller.stream
      .listen((ScheduleEvent event) {
        received.add(event);
        if (received.length == 3 && !doneCompleter.isCompleted) {
          doneCompleter.complete();
        }
      });

  try {
    await doneCompleter.future;
  } finally {
    await subscription.cancel();
    await controller.close();
  }

  return received;
}

/// Порівнює поведінку `await for` та `listen(cancelOnError: false)`
/// при виникненні помилки всередині потоку (на елементі з індексом [failAtIndex]).
Future<({List<String> awaitForLog, List<String> listenLog})>
compareMidStreamErrorHandling(
  AsyncRepository<Lesson> repository, {
  int failAtIndex = 1,
  Duration interval = const Duration(milliseconds: 15),
}) async {
  final awaitForLog = <String>[];
  try {
    await for (final lesson in repository.watchAll(
      interval: interval,
      failAtIndex: failAtIndex,
    )) {
      awaitForLog.add('Отримано: ${lesson.subject} (${lesson.type})');
    }
  } on StateError catch (e) {
    awaitForLog.add('Цикл await for перервано помилкою: $e');
  }

  final listenLog = <String>[];
  final doneCompleter = Completer<void>();
  final StreamSubscription<Lesson> subscription = repository
      .watchAll(interval: interval, failAtIndex: failAtIndex)
      .listen(
        (Lesson lesson) {
          listenLog.add('Отримано: ${lesson.subject} (${lesson.type})');
        },
        onError: (Object error) {
          listenLog.add('Оброблено в onError (потік триває): $error');
        },
        onDone: () {
          if (!doneCompleter.isCompleted) {
            doneCompleter.complete();
          }
        },
        cancelOnError: false,
      );

  try {
    await doneCompleter.future;
  } finally {
    await subscription.cancel();
  }

  return (awaitForLog: awaitForLog, listenLog: listenLog);
}

/// Демонструє різницю між потоком одноразової підписки та широкомовним (`broadcast`).
Future<
  ({
    String singleSubscriptionError,
    int broadcastFirstCount,
    int broadcastSecondCount,
  })
>
compareSingleAndBroadcastStreams(List<Lesson> lessons) async {
  final singleController = StreamController<ScheduleEvent>();
  final StreamSubscription<ScheduleEvent> firstSub = singleController.stream
      .listen((_) {});
  var singleError = '';

  try {
    final StreamSubscription<ScheduleEvent> secondSub = singleController.stream
        .listen((_) {});
    await secondSub.cancel();
  } on StateError catch (e) {
    singleError = e.toString();
  } finally {
    await firstSub.cancel();
    await singleController.close();
  }

  final broadcastController = StreamController<ScheduleEvent>.broadcast();
  var countA = 0;
  var countB = 0;

  final StreamSubscription<ScheduleEvent> subA = broadcastController.stream
      .listen((_) => countA++);
  final StreamSubscription<ScheduleEvent> subB = broadcastController.stream
      .listen((_) => countB++);

  try {
    broadcastController
      ..add(ScheduleEvent(action: 'ДОДАНО', lesson: lessons[0]))
      ..add(ScheduleEvent(action: 'ОНОВЛЕНО', lesson: lessons[1]));
    await Future<void>.delayed(const Duration(milliseconds: 20));
  } finally {
    await subA.cancel();
    await subB.cancel();
    await broadcastController.close();
  }

  return (
    singleSubscriptionError: singleError,
    broadcastFirstCount: countA,
    broadcastSecondCount: countB,
  );
}

/// Будує конвеєр трансформації потоку подій предметної області (`where -> map -> take`).
Stream<String> buildScheduleEventPipeline(
  Stream<ScheduleEvent> source, {
  double minRating = highRatingThreshold,
  int takeCount = 3,
}) => source
    .where((event) => event.lesson.rating >= minRating)
    .map(
      (event) =>
          '[${event.action}] ${event.lesson.subject} '
          '(${event.lesson.type}, оцінка ${event.lesson.rating}, ауд. ${event.lesson.room})',
    )
    .take(takeCount);

/// Важке синхронне обчислення: моделює аналіз варіантів розкладу та
/// обчислює контрольну суму навантаження за [iterations] проходів.
int computeScheduleHeavyDigest(
  List<Lesson> lessons, {
  int iterations = 1200000,
}) {
  var digest = 0;
  for (var i = 0; i < iterations; i++) {
    for (final lesson in lessons) {
      final weight = (lesson.rating * 100).round();
      digest =
          (digest * 31 +
              lesson.durationMinutes * weight +
              lesson.day.weekdayNumber +
              i) &
          0x7FFFFFFF;
    }
  }
  return digest;
}

/// Заміряє час виконання важкого синхронного обчислення в головному ізоляті та через `Isolate.run`,
/// а також перевіряє збіг результатів і спробу змінити глобальну змінну [globalIsolateProbe] всередині ізолята.
Future<
  ({
    int mainIsolateMs,
    int workerIsolateMs,
    int sequentialTwoTasksMs,
    int parallelTwoIsolatesMs,
    int mainDigest,
    int workerDigest,
    bool digestsMatch,
    int globalBefore,
    int globalInsideWorker,
    int globalAfterInMain,
  })
>
benchmarkScheduleIsolate(
  List<Lesson> lessons, {
  int iterations = 1200000,
}) async {
  globalIsolateProbe = 100;
  final globalBefore = globalIsolateProbe;

  final mainWatch = Stopwatch()..start();
  final mainDigest = computeScheduleHeavyDigest(
    lessons,
    iterations: iterations,
  );
  mainWatch.stop();

  final workerWatch = Stopwatch()..start();
  final (:workerDigest, :workerProbeValue) = await Isolate.run(() {
    globalIsolateProbe = 777;
    final result = computeScheduleHeavyDigest(lessons, iterations: iterations);
    return (workerDigest: result, workerProbeValue: globalIsolateProbe);
  });
  workerWatch.stop();

  final seqTwoWatch = Stopwatch()..start();
  computeScheduleHeavyDigest(lessons, iterations: iterations);
  computeScheduleHeavyDigest(lessons, iterations: iterations);
  seqTwoWatch.stop();

  final parTwoWatch = Stopwatch()..start();
  await Future.wait<int>(<Future<int>>[
    Isolate.run(
      () => computeScheduleHeavyDigest(lessons, iterations: iterations),
    ),
    Isolate.run(
      () => computeScheduleHeavyDigest(lessons, iterations: iterations),
    ),
  ]);
  parTwoWatch.stop();

  return (
    mainIsolateMs: mainWatch.elapsedMilliseconds,
    workerIsolateMs: workerWatch.elapsedMilliseconds,
    sequentialTwoTasksMs: seqTwoWatch.elapsedMilliseconds,
    parallelTwoIsolatesMs: parTwoWatch.elapsedMilliseconds,
    mainDigest: mainDigest,
    workerDigest: workerDigest,
    digestsMatch: mainDigest == workerDigest,
    globalBefore: globalBefore,
    globalInsideWorker: workerProbeValue,
    globalAfterInMain: globalIsolateProbe,
  );
}
