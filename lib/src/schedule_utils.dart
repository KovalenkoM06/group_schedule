/// Вхідні дані, валідація, конвеєри обробки колекцій та побудова текстового звіту.
library;

import 'models.dart';

/// Константний список вхідних рядків розкладу у CSV-подібному форматі (18 записів).
const List<String> rawScheduleInput = <String>[
  'Програмування мовою Dart;Баличев М. Д.;Лекція;Понеділок;2026-10-19T08:30:00;90;4.9;І-304',
  'Програмування мовою Dart;Баличев М. Д.;Лабораторна;Понеділок;2026-10-19T10:15:00;180;5.0;І-212а',
  'Архітектура ПЗ;Смеляков К. С.;Лекція;Понеділок;2026-10-19T13:45:00;90;4.7;Г-401',
  'Організація баз даних;Лановий О. Ф.;Лекція;Вівторок;2026-10-20T08:30:00;90;4.8;З-205',
  'Організація баз даних;Лановий О. Ф.;Лабораторна;Вівторок;2026-10-20T10:15:00;90;4.8;І-108',
  'Компʼютерні мережі;Коваленко А. І.;Лекція;Вівторок;2026-10-20T12:00:00;90;4.5;Г-315',
  'Архітектура ПЗ;Смеляков К. С.;Практична;Середа;2026-10-21T08:30:00;90;4.6;Г-402',
  'Безпека програмних систем;Ткаченко В. П.;Лекція;Середа;2026-10-21T10:15:00;90;4.7;І-310',
  'Безпека програмних систем;Ткаченко В. П.;Лабораторна;Середа;2026-10-21T12:00:00;180;4.9;І-214б',
  'Програмування мовою Dart;Баличев М. Д.;Практична;Четвер;2026-10-22T08:30:00;90;5.0;І-304',
  'Методи оптимізації;Романенко С. В.;Лекція;Четвер;2026-10-22T10:15:00;90;4.2;З-410',
  'Компʼютерні мережі;Коваленко А. І.;Лабораторна;Четвер;2026-10-22T12:00:00;90;4.4;Г-209',
  'Тестування ПЗ;Мельник О. Г.;Лекція;П\'ятниця;2026-10-23T08:30:00;90;4.6;І-405',
  'Програмування мовою Dart;Баличев М. Д.;Консультація;П\'ятниця;2026-10-23T12:00:00;60;4.9;І-101',

  // Запис із порушенням діапазонів (рік 2018, тривалість 350 хв, оцінка 9.5)
  'Застарілий курс;Іванов І. І.;Лекція;Субота;2018-05-10T10:00:00;350;9.5;АУД_БЕЗ_ФОРМАТУ',

  // 3 навмисно пошкоджені записи:
  'Неповний запис;Петренко П. П.;Лекція;Понеділок',
  'Алгоритми і структури даних;Сидоренко О. М.;Лабораторна;Вівторок;2026-10-20T13:45:00;девʼяносто;4.5;І-201',
  'Системне програмування;Кравчук Н. В.;Практична;Середа;некоректна_дата;90;4.3;Г-105',
];

/// Розбирає один рядок [line] у [ParseResult] з описом помилки, якщо рядок пошкоджений.
ParseResult parseLineWithDetails(String line) => Lesson.tryParseCsv(line);

/// Розбирає рядок [line] в об'єкт [Lesson] або повертає `null`, якщо формат некоректний.
Lesson? parseLine(String line) => Lesson.tryParseCsv(line).lesson;

/// Перевіряє діапазони значень об'єкта [lesson] і повертає список знайдених порушень.
List<String> validateLesson(Lesson lesson) {
  final year = lesson.startTime.year;

  return <String>[
    if (!allowedLessonTypes.contains(lesson.type))
      'Невідомий тип заняття "${lesson.type}"',
    if (year < minAllowedYear || year > maxAllowedYear)
      'Рік ($year) виходить за межі $minAllowedYear..$maxAllowedYear',
    if (lesson.durationMinutes < minDurationMinutes ||
        lesson.durationMinutes > maxDurationMinutes)
      'Тривалість (${lesson.durationMinutes} хв) поза межами '
          '$minDurationMinutes..$maxDurationMinutes хв',
    if (lesson.rating < minCourseRating || lesson.rating > maxCourseRating)
      'Оцінка (${lesson.rating}) поза межами $minCourseRating..$maxCourseRating',
    if (!lesson.hasValidRoomFormat)
      'Неправильний формат аудиторії "${lesson.room}"',
  ];
}

/// Відбирає лише коректні записи зі списку рядків [lines] через конвеєр і tear-off `parseLine`.
List<Lesson> parseValidLessons(Iterable<String> lines) => lines
    .map(parseLine)
    .whereType<Lesson>()
    .where((lesson) => validateLesson(lesson).isEmpty)
    .toList();

/// Обчислює зведені показники за списком занять [lessons] і повертає їх одним записом [ScheduleSummary].
ScheduleSummary summarizeSchedule(Iterable<Lesson> lessons) {
  final list = lessons.toList();
  final totalMinutes = calculateTotalMinutes(list);
  final selfStudyMinutes = list
      .map((lesson) => lesson.recommendedSelfStudyMinutes)
      .fold<int>(0, (sum, value) => sum + value);
  final averageRating = calculateAverageRating(list);

  return (
    totalCount: list.length,
    totalMinutes: totalMinutes,
    selfStudyMinutes: selfStudyMinutes,
    averageRating: averageRating,
  );
}

/// Класифікує навчальне навантаження заняття [lesson] через зіставлення зі зразком та охоронці (`when`).
String classifyLessonLoad(Lesson lesson) => switch (lesson) {
  Lesson(:final activity, :final durationMinutes, :final rating)
      when activity is LabActivity &&
          durationMinutes >= 180 &&
          rating >= highRatingThreshold =>
    'Інтенсивний практикум (подвійна лабораторна, високий рейтинг)',
  Lesson(:final activity, :final rating)
      when activity is LectureActivity && rating >= highRatingThreshold =>
    'Ключова потокова лекція профільної дисципліни',
  Lesson(:final day, :final activity)
      when day == DayOfWeek.friday && activity is ConsultationActivity =>
    'Підсумкова консультація наприкінці тижня',
  Lesson(:final durationMinutes) when durationMinutes > 90 =>
    'Подовжене аудиторне заняття ($durationMinutes хв)',
  _ => 'Стандартне планове заняття',
};

/// Конвеєр 1 (Сума): рахує загальну тривалість занять у хвилинах через `where -> map -> fold`.
int calculateTotalMinutes(Iterable<Lesson> lessons, {String? type}) => lessons
    .where((lesson) => type == null || lesson.type == type)
    .map((lesson) => lesson.durationMinutes)
    .fold<int>(0, (sum, minutes) => sum + minutes);

/// Конвеєр 2 (Середнє): обчислює середній рейтинг занять через `where -> map -> fold`.
double calculateAverageRating(Iterable<Lesson> lessons, {String? dayOfWeek}) {
  final result = lessons
      .where((lesson) => dayOfWeek == null || lesson.dayOfWeek == dayOfWeek)
      .map((lesson) => lesson.rating)
      .fold<({double sum, int count})>((
        sum: 0.0,
        count: 0,
      ), (acc, rating) => (sum: acc.sum + rating, count: acc.count + 1));
  return result.count == 0 ? 0.0 : result.sum / result.count;
}

/// Конвеєр 3 (Мінімум/максимум): знаходить мінімальну і максимальну тривалість заняття.
({int min, int max})? findMinMaxDuration(
  Iterable<Lesson> lessons, {
  String? teacher,
}) => lessons
    .where((lesson) => teacher == null || lesson.teacher == teacher)
    .map((lesson) => lesson.durationMinutes)
    .fold<({int min, int max})?>(
      null,
      (acc, duration) => acc == null
          ? (min: duration, max: duration)
          : (
              min: duration < acc.min ? duration : acc.min,
              max: duration > acc.max ? duration : acc.max,
            ),
    );

/// Шукає перше заняття за назвою дисципліни [subject] через `firstOrNull`.
Lesson? findFirstBySubject(Iterable<Lesson> lessons, String subject) =>
    lessons.where((lesson) => lesson.subject == subject).firstOrNull;

/// Групує заняття у `Map<String, List<Lesson>>` за днем тижня.
Map<String, List<Lesson>> groupByDay(Iterable<Lesson> lessons) {
  final grouped = <String, List<Lesson>>{};
  for (final lesson in lessons) {
    grouped.putIfAbsent(lesson.dayOfWeek, () => <Lesson>[]).add(lesson);
  }
  return grouped;
}

/// Сортує заняття за часом початку (перший критерій) з перемиканням напряму [ascending].
List<Lesson> sortByStartTime(
  Iterable<Lesson> lessons, {
  bool ascending = true,
}) {
  final list = lessons.toList()
    ..sort((a, b) {
      final cmp = a.startTime.compareTo(b.startTime);
      return ascending ? cmp : -cmp;
    });
  return list;
}

/// Сортує заняття за оцінкою та тривалістю (другий критерій) з параметром [ascending].
List<Lesson> sortByRatingAndDuration(
  Iterable<Lesson> lessons, {
  bool ascending = false,
}) {
  final list = lessons.toList()
    ..sort((a, b) {
      var cmp = a.rating.compareTo(b.rating);
      if (cmp == 0) {
        cmp = a.durationMinutes.compareTo(b.durationMinutes);
      }
      return ascending ? cmp : -cmp;
    });
  return list;
}

/// Замикання-лічильник оброблених записів, яке захоплює локальну змінну `count`.
int Function() makeProcessedCounter([int start = 0]) {
  var count = start;
  return () {
    count++;
    return count;
  };
}

/// Замикання (фабрика предикатів), що захоплює підрядок прізвища [teacherPart] для фільтрації.
bool Function(Lesson) makeTeacherFilter(String teacherPart) {
  final query = teacherPart.trim().toLowerCase();
  return (lesson) => lesson.teacher.toLowerCase().contains(query);
}

/// Перевіряє формат аудиторії [room] регулярним виразом.
bool isValidRoom(String room) => room.isValidRoomCode;

/// Маскує номер кабінету в шифрі аудиторії [room] (наприклад, `І-304` -> `І-3**`).
String maskRoomNumber(String room) => room.maskRoomCode();

/// Обчислює вік запису [lesson] у днях відносно [now] через `DateTime.difference` і `Duration`.
int calculateAgeInDays(Lesson lesson, {DateTime? now}) =>
    lesson.startTime.ageInDays(now: now);

/// Формує текстовий звіт за списком занять [items] за допомогою [StringBuffer].
String buildReport(
  List<Lesson> items, {
  int topCount = defaultTopCount,
  bool ascending = false,
  String separator = defaultColumnSeparator,
  bool maskRooms = false,
  DateTime? now,
}) {
  final buffer = StringBuffer()
    ..writeln('=== ЗВІТ ПО РОЗКЛАДУ ЗАНЯТЬ ГРУПИ (Варіант 4) ===');

  if (items.isEmpty) {
    buffer.writeln('Немає коректних записів для побудови звіту.');
    return buffer.toString();
  }

  final (:totalCount, :totalMinutes, :selfStudyMinutes, :averageRating) =
      summarizeSchedule(items);

  buffer
    ..writeln('Усього коректних занять: $totalCount')
    ..writeln(
      'Сумарна тривалість: $totalMinutes хв '
      '(самостійна робота: $selfStudyMinutes хв)',
    )
    ..writeln(
      'Середній рейтинг дисциплін: ${averageRating.toStringAsFixed(2)}',
    );

  if (findMinMaxDuration(items) case (:final min, :final max)) {
    buffer.writeln('Тривалість занять: мін = $min хв, макс = $max хв');
  }

  buffer
    ..writeln()
    ..writeln('Топ-$topCount занять (ascending: $ascending):');

  final sorted = sortByRatingAndDuration(items, ascending: ascending);
  for (final lesson in sorted.take(topCount)) {
    final roomText = maskRooms ? lesson.maskedRoom : lesson.room;
    final ageDays = calculateAgeInDays(lesson, now: now);
    final dateStr = lesson.startTime.toScheduleFormat();

    final line = <String>[
      lesson.dayOfWeek,
      dateStr,
      lesson.subject,
      lesson.type,
      lesson.teacher,
      '${lesson.durationMinutes} хв (${lesson.academicHours.toStringAsFixed(1)} акад. год)',
      'оцінка ${lesson.rating}',
      'ауд. $roomText',
      'вік: $ageDays дн.',
    ].join(separator);

    buffer.writeln('  $line');
  }

  buffer
    ..writeln()
    ..writeln('Групування за днями тижня:');

  final grouped = groupByDay(items);
  for (final day in DayOfWeek.values) {
    final dayLessons = grouped[day.label];
    if (dayLessons != null) {
      final dayMinutes = calculateTotalMinutes(dayLessons);
      final dayAvg = calculateAverageRating(dayLessons);
      buffer.writeln(
        '  - ${day.label} (${day.shortName}): ${dayLessons.length} занять, '
        'сумарно $dayMinutes хв, середній бал ${dayAvg.toStringAsFixed(2)}',
      );
    }
  }

  return buffer.toString();
}
