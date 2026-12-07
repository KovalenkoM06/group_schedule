import 'dart:io';

import 'package:args/args.dart';
import 'package:group_schedule/group_schedule.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

/// Тонка точка входу HTTP-сервісу розкладу на базі `shelf`.
///
/// Усі обробники маршрутів і middleware винесені в `lib/src/server.dart`.
Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('host', defaultsTo: 'localhost', help: 'Адреса прив\'язки.')
    ..addOption('port', abbr: 'p', defaultsTo: '8080', help: 'Порт сервера.')
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Показати довідку.');

  final ArgResults parsed;
  try {
    parsed = parser.parse(arguments);
  } on FormatException catch (error) {
    stderr.writeln('Помилка аргументів сервера: ${error.message}');
    exitCode = exitCodeUsage;
    return;
  }

  if (parsed.flag('help')) {
    stdout.writeln('Запуск HTTP-сервісу розкладу (shelf):');
    stdout.writeln(parser.usage);
    return;
  }

  final host = parsed.option('host') ?? 'localhost';
  final port = int.tryParse(parsed.option('port') ?? '8080');
  if (port == null || port <= 0 || port > 65535) {
    stderr.writeln('Некоректний порт: ${parsed.option('port')}');
    exitCode = exitCodeUsage;
    return;
  }

  final repository = AsyncRepository<Lesson>(
    operationDelay: const Duration(milliseconds: 5),
  );
  await repository.saveAll(parseValidLessons(rawScheduleInput));

  final handler = buildScheduleHandler(repository);
  final server = await shelf_io.serve(handler, host, port);
  stdout.writeln(
    'HTTP-сервіс розкладу запущено на http://${server.address.host}:${server.port}',
  );
  stdout.writeln('Доступні маршрути: GET /items, GET /items/<id>, POST /items');
}
