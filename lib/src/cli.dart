import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'api_client.dart';
import 'models.dart';
import 'schedule_utils.dart';
import 'storage.dart';

/// Код завершення для помилок використання аргументів CLI (конвенція sysexits).
const int exitCodeUsage = 64;

/// Будує парсер аргументів командного рядка для утиліти розкладу.
ArgParser buildCliArgParser() {
  final listParser = ArgParser()
    ..addOption(
      'day',
      abbr: 'w',
      help: 'Фільтр за днем тижня (наприклад: Пн або Понеділок).',
    )
    ..addOption(
      'teacher',
      abbr: 't',
      help: 'Фільтр за прізвищем або фрагментом імені викладача.',
    )
    ..addOption(
      'top',
      abbr: 'n',
      help: 'Показати лише топ-N занять за рейтингом.',
    )
    ..addFlag(
      'from-json',
      negatable: false,
      help: 'Завантажити розклад із файлу schedule.json у каталозі --data-dir.',
    )
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Показати довідку.');

  final exportParser = ArgParser()
    ..addOption(
      'output',
      abbr: 'o',
      defaultsTo: 'schedule.json',
      help: 'Ім\'я JSON-файлу всередині --data-dir.',
    )
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Показати довідку.');

  final streamParser = ArgParser()
    ..addOption(
      'file',
      abbr: 'f',
      defaultsTo: 'large_schedule.csv',
      help: 'Ім\'я або шлях до CSV-файлу для потокового читання.',
    )
    ..addFlag(
      'generate',
      negatable: false,
      help: 'Згенерувати великий тестовий CSV-файл перед потоковим читанням.',
    )
    ..addOption(
      'repeats',
      abbr: 'r',
      defaultsTo: '200',
      help: 'Кількість повторень базового набору рядків при --generate.',
    )
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Показати довідку.');

  final fetchParser = ArgParser()
    ..addOption(
      'limit',
      abbr: 'l',
      defaultsTo: '5',
      help: 'Кількість записів для завантаження з відкритого REST API.',
    )
    ..addFlag(
      'save',
      negatable: false,
      help: 'Зберегти отримані семінари у remote_schedule.json.',
    )
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Показати довідку.');

  return ArgParser()
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Показати загальну довідку щодо команд та опцій.',
    )
    ..addOption(
      'data-dir',
      abbr: 'd',
      defaultsTo: 'data',
      help: 'Каталог для збереження та читання JSON/CSV файлів.',
    )
    ..addCommand('list', listParser)
    ..addCommand('export', exportParser)
    ..addCommand('stream', streamParser)
    ..addCommand('fetch', fetchParser);
}

/// Виконує CLI-команду розкладу за переданими аргументами [arguments].
///
/// Повертає код завершення (`0` — успіх, [exitCodeUsage] — помилка аргументів,
/// `1` — помилка файлової системи або мережі). Помилки записуються в [err]
/// (за замовчуванням [stderr]).
Future<int> runCli(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  http.Client? httpClient,
  Uri? apiBaseUri,
}) async {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  final parser = buildCliArgParser();

  final ArgResults parsed;
  try {
    parsed = parser.parse(arguments);
  } on FormatException catch (error) {
    stderrSink.writeln('Помилка аргументів: ${error.message}');
    stderrSink.writeln('Використайте --help для перегляду доступних команд.');
    return exitCodeUsage;
  }

  if (parsed.flag('help') || parsed.command == null) {
    _printRootUsage(stdoutSink, parser);
    return 0;
  }

  final dataDir = parsed.option('data-dir') ?? 'data';
  final storage = JsonScheduleStorage(dataDir);
  final command = parsed.command;
  if (command == null) {
    _printRootUsage(stdoutSink, parser);
    return 0;
  }

  if (command.flag('help')) {
    final commandParser = parser.commands[command.name];
    stdoutSink.writeln('Команда: group_schedule ${command.name}');
    if (commandParser != null) {
      stdoutSink.writeln(commandParser.usage);
    }
    return 0;
  }

  return switch (command.name) {
    'list' => _handleListCommand(command, storage, stdoutSink, stderrSink),
    'export' => _handleExportCommand(command, storage, stdoutSink, stderrSink),
    'stream' => _handleStreamCommand(command, storage, stdoutSink, stderrSink),
    'fetch' => _handleFetchCommand(
      command,
      storage,
      stdoutSink,
      stderrSink,
      httpClient: httpClient,
      apiBaseUri: apiBaseUri,
    ),
    _ => _unknownCommand(command.name, stderrSink),
  };
}

void _printRootUsage(StringSink out, ArgParser parser) {
  out.writeln('Утиліта керування розкладом занять групи (group_schedule)');
  out.writeln('');
  out.writeln('Використання:');
  out.writeln(
    '  dart run bin/group_schedule.dart [глобальні опції] <команда> [опції]',
  );
  out.writeln('');
  out.writeln('Глобальні опції:');
  out.writeln(parser.usage);
  out.writeln('');
  out.writeln('Команди:');
  out.writeln('  list    Показати та відфільтрувати заняття розкладу');
  out.writeln('  export  Зберегти валідні заняття у JSON-файл');
  out.writeln(
    '  stream  Потоково прочитати великий CSV-файл без завантаження у пам\'ять',
  );
  out.writeln('  fetch   Завантажити гостьові семінари з відкритого REST API');
  out.writeln('');
  out.writeln(
    'Для довідки щодо команди: dart run bin/group_schedule.dart <команда> --help',
  );
}

int _unknownCommand(String? name, StringSink err) {
  err.writeln('Невідома команда: $name');
  return exitCodeUsage;
}

Future<int> _handleListCommand(
  ArgResults command,
  JsonScheduleStorage storage,
  StringSink out,
  StringSink err,
) async {
  final List<Lesson> sourceLessons;
  if (command.flag('from-json')) {
    try {
      sourceLessons = await storage.loadLessons();
    } on FileSystemException catch (error) {
      err.writeln('Не вдалося прочитати JSON-файл: ${error.message}');
      return 1;
    } on FormatException catch (error) {
      err.writeln('Помилка формату JSON: ${error.message}');
      return 1;
    }
  } else {
    sourceLessons = parseValidLessons(rawScheduleInput);
  }

  var filtered = List<Lesson>.of(sourceLessons);

  final dayArg = command.option('day');
  if (dayArg != null && dayArg.trim().isNotEmpty) {
    final targetDay = DayOfWeek.tryParse(dayArg);
    if (targetDay == null) {
      err.writeln('Невідомий день тижня для --day: "$dayArg"');
      return exitCodeUsage;
    }
    filtered = filtered.where((lesson) => lesson.day == targetDay).toList();
  }

  final teacherArg = command.option('teacher');
  if (teacherArg != null && teacherArg.trim().isNotEmpty) {
    filtered = filtered.where(makeTeacherFilter(teacherArg)).toList();
  }

  final topArg = command.option('top');
  if (topArg != null && topArg.trim().isNotEmpty) {
    final topCount = int.tryParse(topArg);
    if (topCount == null || topCount <= 0) {
      err.writeln('Параметр --top має бути додатним цілим числом: "$topArg"');
      return exitCodeUsage;
    }
    filtered = sortByRatingAndDuration(filtered).take(topCount).toList();
  } else {
    filtered = sortByStartTime(filtered);
  }

  if (filtered.isEmpty) {
    out.writeln('За заданими фільтрами занять не знайдено.');
    return 0;
  }

  out.writeln('Знайдено занять: ${filtered.length}');
  for (final lesson in filtered) {
    out.writeln(
      '  - [${lesson.day.shortName} ${lesson.startTime.toScheduleFormat()}] '
      '${lesson.subject} (${lesson.type}) | ${lesson.teacher} | '
      'ауд. ${lesson.room} | рейтинг ${lesson.rating.toStringAsFixed(1)}',
    );
  }
  return 0;
}

Future<int> _handleExportCommand(
  ArgResults command,
  JsonScheduleStorage storage,
  StringSink out,
  StringSink err,
) async {
  final fileName = command.option('output') ?? 'schedule.json';
  final lessons = parseValidLessons(rawScheduleInput);
  try {
    final file = await storage.saveLessons(lessons, fileName: fileName);
    out.writeln('Збережено ${lessons.length} занять у ${file.path}');
    return 0;
  } on FileSystemException catch (error) {
    err.writeln('Помилка запису JSON-файлу: ${error.message}');
    return 1;
  }
}

Future<int> _handleStreamCommand(
  ArgResults command,
  JsonScheduleStorage storage,
  StringSink out,
  StringSink err,
) async {
  final fileArg = command.option('file') ?? 'large_schedule.csv';
  final filePath = p.isAbsolute(fileArg)
      ? fileArg
      : storage.resolvePath(fileArg);

  if (command.flag('generate')) {
    final rawRepeats = command.option('repeats') ?? '200';
    final repeats = int.tryParse(rawRepeats);
    if (repeats == null || repeats <= 0) {
      err.writeln('Параметр --repeats має бути додатним числом: "$rawRepeats"');
      return exitCodeUsage;
    }
    try {
      final generated = await storage.writeSampleLargeCsv(
        fileName: p.basename(filePath),
        repeats: repeats,
      );
      out.writeln('Згенеровано великий CSV-файл: ${generated.path}');
    } on FileSystemException catch (error) {
      err.writeln('Помилка генерації CSV-файлу: ${error.message}');
      return 1;
    }
  }

  try {
    final summary = await readScheduleCsvStream(filePath);
    out.writeln('Потокове читання завершено для: $filePath');
    out.writeln('  Усього рядків:     ${summary.totalLines}');
    out.writeln('  Валідних занять:   ${summary.validCount}');
    out.writeln('  Відхилених рядків: ${summary.invalidCount}');
    out.writeln('  Сумарна тривалість: ${summary.totalMinutes} хв');
    out.writeln('  Прев\'ю у пам\'яті:  ${summary.preview.length} запис(ів)');
    return 0;
  } on FileSystemException catch (error) {
    err.writeln('Не вдалося відкрити CSV-файл для читання: ${error.message}');
    return 1;
  }
}

Future<int> _handleFetchCommand(
  ArgResults command,
  JsonScheduleStorage storage,
  StringSink out,
  StringSink err, {
  http.Client? httpClient,
  Uri? apiBaseUri,
}) async {
  final rawLimit = command.option('limit') ?? '5';
  final limit = int.tryParse(rawLimit);
  if (limit == null || limit <= 0) {
    err.writeln('Параметр --limit має бути додатним цілим числом: "$rawLimit"');
    return exitCodeUsage;
  }

  final apiClient = ScheduleApiClient(client: httpClient, baseUri: apiBaseUri);
  try {
    final lessons = await apiClient.fetchGuestSeminars(limit: limit);
    out.writeln('Отримано гостьових семінарів з REST API: ${lessons.length}');
    for (final lesson in lessons) {
      out.writeln(
        '  - [${lesson.day.shortName}] ${lesson.subject} | '
        '${lesson.teacher} | ауд. ${lesson.room} | '
        'рейтинг ${lesson.rating.toStringAsFixed(1)}',
      );
    }

    if (command.flag('save')) {
      final file = await storage.saveLessons(
        lessons,
        fileName: 'remote_schedule.json',
      );
      out.writeln('Збережено зовнішні семінари у ${file.path}');
    }
    return 0;
  } on ApiConnectionException catch (error) {
    err.writeln('Збій мережевого з\'єднання: ${error.message}');
    return 1;
  } on ApiStatusException catch (error) {
    err.writeln(
      'Неуспішний код відповіді HTTP (${error.statusCode}): ${error.message}',
    );
    return 1;
  } on ApiPayloadException catch (error) {
    err.writeln('Некоректне тіло відповіді API: ${error.message}');
    return 1;
  } on FileSystemException catch (error) {
    err.writeln('Не вдалося зберегти отримані дані: ${error.message}');
    return 1;
  }
}
