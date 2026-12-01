import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'models.dart';
import 'schedule_utils.dart';

/// Зведена статистика потокового читання CSV-файлу розкладу.
typedef StreamImportSummary = ({
  int totalLines,
  int validCount,
  int invalidCount,
  int totalMinutes,
  List<Lesson> preview,
});

/// Сховище для збереження та завантаження списку занять у форматі JSON.
///
/// Усі шляхи до файлів формуються через `package:path`, щоб код однаково
/// працював на Windows, Linux і macOS.
class JsonScheduleStorage {
  /// Створює файлове сховище у каталозі [directoryPath].
  const JsonScheduleStorage(this.directoryPath);

  /// Базовий каталог для збереження файлів розкладу.
  final String directoryPath;

  /// Повертає повний шлях до файлу [fileName] усередині [directoryPath].
  String resolvePath(String fileName) => p.join(directoryPath, fileName);

  /// Зберігає список занять [lessons] у JSON-файл [fileName] у кодуванні UTF-8.
  Future<File> saveLessons(
    List<Lesson> lessons, {
    String fileName = 'schedule.json',
  }) async {
    final directory = Directory(directoryPath);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    final file = File(resolvePath(fileName));
    final payload = lessons.map((lesson) => lesson.toJson()).toList();
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString('${encoder.convert(payload)}\n', encoding: utf8);
    return file;
  }

  /// Завантажує список занять із JSON-файлу [fileName].
  ///
  /// Кидає [FileSystemException], якщо файл не існує, або [FormatException],
  /// якщо JSON пошкоджений чи не містить коректного масиву об'єктів [Lesson].
  Future<List<Lesson>> loadLessons({String fileName = 'schedule.json'}) async {
    final file = File(resolvePath(fileName));
    final content = await file.readAsString(encoding: utf8);
    final Object? decoded = jsonDecode(content);

    if (decoded is! List<Object?>) {
      throw const FormatException('Очікувався JSON-масив занять');
    }

    final result = <Lesson>[];
    for (var i = 0; i < decoded.length; i++) {
      final item = decoded[i];
      if (item is! Map<String, Object?>) {
        throw FormatException('Елемент #$i у JSON не є об\'єктом заняття');
      }
      try {
        result.add(Lesson.fromJson(item));
      } on TypeError catch (error) {
        throw FormatException('Некоректний тип поля в елементі #$i: $error');
      }
    }
    return result;
  }

  /// Генерує великий CSV-файл розкладу потоковим записом для демонстрації [readScheduleCsvStream].
  Future<File> writeSampleLargeCsv({
    String fileName = 'large_schedule.csv',
    int repeats = 200,
  }) async {
    if (repeats <= 0) {
      throw ArgumentError.value(repeats, 'repeats', 'Має бути більше нуля');
    }
    final directory = Directory(directoryPath);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    final file = File(resolvePath(fileName));
    final sink = file.openWrite(encoding: utf8);
    try {
      for (var i = 0; i < repeats; i++) {
        for (final line in rawScheduleInput) {
          sink.writeln(line);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return file;
  }
}

/// Читає текстовий CSV-файл [filePath] потоково через [File.openRead],
/// не завантажуючи увесь файл у пам'ять цілком.
///
/// Підраховує кількість коректних і пошкоджених рядків, сумарну тривалість
/// та зберігає у пам'яті щонайбільше [previewLimit] перших розібраних занять.
Future<StreamImportSummary> readScheduleCsvStream(
  String filePath, {
  int previewLimit = 5,
}) async {
  final file = File(filePath);
  final lines = file
      .openRead()
      .transform(utf8.decoder)
      .transform(const LineSplitter());

  var totalLines = 0;
  var validCount = 0;
  var invalidCount = 0;
  var totalMinutes = 0;
  final preview = <Lesson>[];

  await for (final line in lines) {
    totalLines++;
    final (:lesson, :error) = Lesson.tryParseCsv(line);
    if (lesson == null || error != null) {
      invalidCount++;
      continue;
    }
    final issues = validateLesson(lesson);
    if (issues.isNotEmpty) {
      invalidCount++;
      continue;
    }

    validCount++;
    totalMinutes += lesson.durationMinutes;
    if (preview.length < previewLimit) {
      preview.add(lesson);
    }
  }

  return (
    totalLines: totalLines,
    validCount: validCount,
    invalidCount: invalidCount,
    totalMinutes: totalMinutes,
    preview: List<Lesson>.unmodifiable(preview),
  );
}
