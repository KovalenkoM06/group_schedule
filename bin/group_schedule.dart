import 'dart:io';

import 'package:group_schedule/group_schedule.dart';

/// Тонка точка входу консольної утиліти розкладу занять групи.
///
/// Уся логіка розбору аргументів, збереження JSON, потокового читання
/// та роботи з REST API винесена у бібліотеку `lib/src/`.
Future<void> main(List<String> arguments) async {
  exitCode = await runCli(arguments);
}
