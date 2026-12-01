/// Доменні моделі, перелічення, розширення та ієрархія активностей розкладу (варіант 4).
library;

/// Роздільник полів у вхідних рядках розкладу.
const String fieldSeparator = ';';

/// Кількість полів в одному записі розкладу.
const int expectedFieldsCount = 8;

/// Мінімальний допустимий рік для заняття.
const int minAllowedYear = 2024;

/// Максимальний допустимий рік для заняття.
const int maxAllowedYear = 2030;

/// Мінімальна тривалість заняття у хвилинах.
const int minDurationMinutes = 45;

/// Максимальна тривалість заняття у хвилинах.
const int maxDurationMinutes = 240;

/// Мінімальна оцінка (рейтинг) складності/важливості курсу.
const double minCourseRating = 1.0;

/// Максимальна оцінка (рейтинг) курсу.
const double maxCourseRating = 5.0;

/// Тривалість однієї академічної години у хвилинах.
const int academicHourMinutes = 45;

/// Поріг високого рейтингу дисципліни.
const double highRatingThreshold = 4.8;

/// Кількість записів для виведення у звіті за замовчуванням.
const int defaultTopCount = 5;

/// Роздільник стовпців у текстовому звіті за замовчуванням.
const String defaultColumnSeparator = ' | ';

/// Перелічення навчальних днів тижня з полями, константним конструктором і методами.
enum DayOfWeek {
  /// Понеділок.
  monday('Понеділок', 'Пн', 1),

  /// Вівторок.
  tuesday('Вівторок', 'Вт', 2),

  /// Середа.
  wednesday('Середа', 'Ср', 3),

  /// Четвер.
  thursday('Четвер', 'Чт', 4),

  /// П'ятниця.
  friday("П'ятниця", 'Пт', 5),

  /// Субота.
  saturday('Субота', 'Сб', 6, isWeekend: true);

  /// Створює елемент перелічення дня тижня.
  const DayOfWeek(
    this.label,
    this.shortName,
    this.weekdayNumber, {
    this.isWeekend = false,
  });

  /// Повна назва дня тижня українською.
  final String label;

  /// Скорочене позначення дня тижня.
  final String shortName;

  /// Порядковий номер дня у тижні (1..6).
  final int weekdayNumber;

  /// Ознака вихідного або факультативного дня.
  final bool isWeekend;

  /// Перевіряє, чи відповідає рядок [raw] назві або скороченню цього дня.
  bool matchesText(String raw) {
    final normalized = raw.trim().toLowerCase();
    return label.toLowerCase() == normalized ||
        shortName.toLowerCase() == normalized;
  }

  /// Розбирає назву дня тижня з рядка [raw] або повертає `null`.
  static DayOfWeek? tryParse(String raw) =>
      values.where((day) => day.matchesText(raw)).firstOrNull;
}

/// Список навчальних днів тижня.
const List<String> allowedDays = <String>[
  'Понеділок',
  'Вівторок',
  'Середа',
  'Четвер',
  "П'ятниця",
  'Субота',
];

/// Допустимі типи занять.
const Set<String> allowedLessonTypes = <String>{
  'Лекція',
  'Лабораторна',
  'Практична',
  'Консультація',
};

/// Опорна дата для підрахунку віку записів у днях.
final DateTime currentSemesterDate = DateTime(2026, 10, 27);

/// Регулярний вираз з іменованими групами для перевірки формату аудиторії (наприклад, І-304 або І-212а).
final RegExp roomRegExp = RegExp(
  r'^(?<building>[А-ЯІЇЄҐA-Z]+)-(?<floor>[1-9])(?<room>\d{2}[а-яіїєґa-z]?)$',
);

/// Методи розширення для рядків із шифром аудиторії.
extension RoomStringExtension on String {
  /// Повертає `true`, якщо рядок відповідає шаблону шифру аудиторії.
  bool get isValidRoomCode => roomRegExp.hasMatch(trim());

  /// Повертає замаскований шифр аудиторії (наприклад, `І-304` -> `І-3**`).
  String maskRoomCode() {
    final match = roomRegExp.firstMatch(trim());
    if (match == null) {
      return this;
    }
    return '${match.namedGroup('building')}-${match.namedGroup('floor')}**';
  }
}

/// Методи розширення для форматування дати та обчислення різниці в днях.
extension ScheduleDateTimeExtension on DateTime {
  /// Форматує дату й час початку заняття у вигляді `YYYY-MM-DD HH:MM`.
  String toScheduleFormat() =>
      '$year-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')} '
      '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';

  /// Форматує дату й час у стандартний ISO-рядок `YYYY-MM-DDTHH:MM:SS` для перевірки переповнення.
  String toIsoSecondsString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}T'
      '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}:'
      '${second.toString().padLeft(2, '0')}';

  /// Обчислює вік дати у днях відносно [now] або [currentSemesterDate].
  int ageInDays({DateTime? now}) =>
      (now ?? currentSemesterDate).difference(this).inDays;
}

/// Інтерфейс для сутностей, які мають унікальний рядковий ідентифікатор.
abstract interface class Identifiable {
  /// Унікальний ідентифікатор сутності у сховищі.
  String get id;
}

/// Запечатаний базовий клас (sealed class) ієрархії видів навчальної активності.
sealed class LessonActivity {
  /// Константний конструктор базового класу активності.
  const LessonActivity(this.typeName);

  /// Назва виду активності.
  final String typeName;

  /// Поліморфний метод оцінки часу самостійної підготовки студента (у хвилинах).
  int estimateSelfStudyMinutes(int classroomMinutes);

  /// Поліморфний опис особливостей проведення заняття.
  String describeActivity();

  /// Створює відповідний підтип [LessonActivity] за назвою типу [type].
  static LessonActivity fromTypeName(String type) => switch (type.trim()) {
    'Лекція' => const LectureActivity(),
    'Лабораторна' => const LabActivity(),
    'Практична' => const PracticeActivity(),
    'Консультація' => const ConsultationActivity(),
    _ => const LectureActivity(hasPresentation: false),
  };
}

/// Підтип для лекційного заняття.
class LectureActivity extends LessonActivity {
  /// Створює опис лекційного заняття.
  const LectureActivity({this.hasPresentation = true}) : super('Лекція');

  /// Чи супроводжується лекція слайд-презентацією.
  final bool hasPresentation;

  @override
  int estimateSelfStudyMinutes(int classroomMinutes) => classroomMinutes ~/ 2;

  @override
  String describeActivity() =>
      hasPresentation ? 'Лекція зі слайдами' : 'Традиційна лекція';
}

/// Підтип для лабораторної роботи зі списком ініціалізації та `assert`.
class LabActivity extends LessonActivity {
  /// Створює опис лабораторного заняття на [variantsCount] варіантів.
  const LabActivity({this.variantsCount = 15})
    : assert(variantsCount > 0, 'Кількість варіантів має бути додатною'),
      super('Лабораторна');

  /// Кількість індивідуальних варіантів у лабораторному практикумі.
  final int variantsCount;

  @override
  int estimateSelfStudyMinutes(int classroomMinutes) => classroomMinutes * 2;

  @override
  String describeActivity() =>
      'Лабораторний практикум ($variantsCount варіантів)';
}

/// Підтип для практичного заняття.
class PracticeActivity extends LessonActivity {
  /// Створює опис практичного заняття з [tasksCount] задачами.
  const PracticeActivity({this.tasksCount = 6})
    : assert(tasksCount > 0, 'Кількість задач має бути додатною'),
      super('Практична');

  /// Кількість практичних задач на пару.
  final int tasksCount;

  @override
  int estimateSelfStudyMinutes(int classroomMinutes) => classroomMinutes;

  @override
  String describeActivity() => 'Практичний розбір ($tasksCount завдань)';
}

/// Четвертий підтип для консультації перед захистом або іспитом.
class ConsultationActivity extends LessonActivity {
  /// Створює опис консультації.
  const ConsultationActivity({this.isRemoteAllowed = true})
    : super('Консультація');

  /// Чи дозволено дистанційне підключення.
  final bool isRemoteAllowed;

  @override
  int estimateSelfStudyMinutes(int classroomMinutes) => classroomMinutes ~/ 3;

  @override
  String describeActivity() =>
      isRemoteAllowed ? 'Дистанційна консультація' : 'Очна консультація';
}

/// Обчислює ваговий коефіцієнт складності за підтипом [activity] через `switch`-вираз без `default`.
double activityWeight(LessonActivity activity) => switch (activity) {
  LectureActivity(:final hasPresentation) => hasPresentation ? 1.0 : 1.1,
  LabActivity(:final variantsCount) => variantsCount >= 15 ? 1.5 : 1.3,
  PracticeActivity(:final tasksCount) => tasksCount >= 5 ? 1.25 : 1.15,
  ConsultationActivity(:final isRemoteAllowed) => isRemoteAllowed ? 0.8 : 0.9,
};

/// Базовий абстрактний клас для будь-якої події, закріпленої за аудиторією університету.
abstract class RoomOccupant {
  /// Константний конструктор для підкласів.
  const RoomOccupant();

  /// Шифр аудиторії, у якій відбувається подія.
  String get room;

  /// Тривалість зайнятості аудиторії у хвилинах.
  int get durationMinutes;
}

/// Домішка з обмеженням `on RoomOccupant` для перевірки та маскування аудиторії.
mixin RoomValidationMixin on RoomOccupant {
  /// Чи має шифр аудиторії коректний формат.
  bool get hasValidRoomFormat => room.isValidRoomCode;

  /// Повертає замаскований номер аудиторії.
  String get maskedRoom => room.maskRoomCode();

  /// Повертає позначення корпусу з шифру аудиторії або `'?'`.
  String get buildingCode =>
      roomRegExp.firstMatch(room.trim())?.namedGroup('building') ?? '?';

  /// Короткий опис завантаженості аудиторії.
  String describeRoomUsage() =>
      'Корпус $buildingCode, ауд. $room ($durationMinutes хв)';
}

/// Окрема гілка ієрархії — позарозкладні академічні заходи (іспити, комісії).
abstract class AcademicEvent extends RoomOccupant {
  /// Створює академічний захід.
  const AcademicEvent({required this.title, required this.organizer});

  /// Назва заходу.
  final String title;

  /// Відповідальний викладач або екзаменатор.
  final String organizer;
}

/// Клас екзаменаційної сесії (другий клас із іншої гілки ієрархії, що використовує [RoomValidationMixin]).
class ExamSession extends AcademicEvent
    with RoomValidationMixin
    implements Identifiable {
  /// Створює запис про іспит зі списком ініціалізації.
  ExamSession({
    required super.title,
    required super.organizer,
    required this.examDate,
    required this.room,
    this.durationMinutes = 120,
  }) : assert(durationMinutes > 0, 'Тривалість іспиту має бути додатною'),
       id = 'exam_${examDate.toIso8601String()}_$room';

  /// Ідентифікатор іспиту, ініціалізований у списку ініціалізації.
  @override
  final String id;

  /// Дата й час проведення іспиту.
  final DateTime examDate;

  @override
  final String room;

  @override
  final int durationMinutes;

  @override
  String toString() =>
      'ExamSession($title, ${examDate.toScheduleFormat()}, '
      'екзаменатор: $organizer, ${describeRoomUsage()})';
}

/// Внутрішній запис розібраних полів CSV-рядка для передачі в `Lesson._fromParts`.
typedef _ParsedLessonFields = ({
  String subject,
  String teacher,
  String type,
  DayOfWeek day,
  DateTime startTime,
  int durationMinutes,
  double rating,
  String room,
});

/// Незмінний клас-сутність заняття в розкладі групи з первинним конструктором (Dart 3.13).
class const Lesson({
  required final String subject,
  required final String teacher,
  required final String type,
  required final DayOfWeek day,
  required final DateTime startTime,
  @override required final int durationMinutes,
  required final double rating,
  @override required final String room,
  final String? _notes,
}) extends RoomOccupant with RoomValidationMixin implements Identifiable {
  /// Перевірка інваріанта первинного конструктора у списку ініціалізації.
  this : assert(durationMinutes > 0, 'Тривалість має бути додатною'), super();

  /// Допоміжний перенаправляючий конструктор, що приймає вже розібраний запис полів.
  Lesson._fromParts(_ParsedLessonFields fields)
    : this(
        subject: fields.subject,
        teacher: fields.teacher,
        type: fields.type,
        day: fields.day,
        startTime: fields.startTime,
        durationMinutes: fields.durationMinutes,
        rating: fields.rating,
        room: fields.room,
      );

  /// Іменований конструктор `fromCsv`, який створює екземпляр із CSV-рядка [line].
  ///
  /// Кидає [FormatException], якщо рядок не відповідає очікуваному формату.
  Lesson.fromCsv(String line) : this._fromParts(_requireValidCsvFields(line));

  /// Фабричний конструктор із кешуванням розібраних екземплярів у статичному полі [_cache].
  factory Lesson.cached(String line) {
    final key = line.trim();
    return _cache.putIfAbsent(key, () => Lesson.fromCsv(key));
  }

  /// Фабричний конструктор, який повертає розібраний об'єкт або [defaultLesson] у разі помилки.
  factory Lesson.fromCsvOrDefault(String line) =>
      tryParseCsv(line).lesson ?? defaultLesson;

  /// Фабричний конструктор для відновлення заняття з JSON-словника [json] вручну.
  ///
  /// Виконує явні приведення типів без кодогенерації та перевіряє доменні обмеження.
  /// Кидає [FormatException] або [TypeError], якщо структура або значення некоректні.
  factory Lesson.fromJson(Map<String, Object?> json) {
    final subject = (json['subject'] as String).trim();
    final teacher = (json['teacher'] as String).trim();
    final type = (json['type'] as String).trim();
    final rawDay = (json['day'] as String).trim();
    final rawStartTime = (json['startTime'] as String).trim();
    final durationMinutes = json['durationMinutes'] as int;
    final rating = (json['rating'] as num).toDouble();
    final room = (json['room'] as String).trim();
    final rawNotes = json['notes'] as String?;

    if (subject.isEmpty || teacher.isEmpty || type.isEmpty || room.isEmpty) {
      throw const FormatException(
        'Обов\'язкові текстові поля не можуть бути порожніми',
      );
    }

    final day = DayOfWeek.tryParse(rawDay);
    if (day == null) {
      throw FormatException('Невідомий день тижня у JSON: "$rawDay"');
    }

    final startTime = DateTime.tryParse(rawStartTime);
    if (startTime == null || startTime.toIsoSecondsString() != rawStartTime) {
      throw FormatException('Некоректна дата початку у JSON: "$rawStartTime"');
    }

    if (durationMinutes <= 0) {
      throw FormatException('Тривалість має бути додатною: $durationMinutes');
    }

    if (rating.isNaN || rating < minCourseRating || rating > maxCourseRating) {
      throw FormatException(
        'Рейтинг поза межами [$minCourseRating..$maxCourseRating]: $rating',
      );
    }

    return Lesson(
      subject: subject,
      teacher: teacher,
      type: type,
      day: day,
      startTime: startTime,
      durationMinutes: durationMinutes,
      rating: rating,
      room: room,
      notes: rawNotes,
    );
  }

  /// Серіалізує заняття у JSON-сумісний словник вручну (без кодогенерації).
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'subject': subject,
    'teacher': teacher,
    'type': type,
    'day': day.label,
    'startTime': startTime.toIsoSecondsString(),
    'durationMinutes': durationMinutes,
    'rating': rating,
    'room': room,
    if (_notes != null) 'notes': _notes,
  };

  /// Кеш створених занять за вхідним CSV-рядком.
  static final Map<String, Lesson> _cache = <String, Lesson>{};

  /// Значення заняття за замовчуванням для пошкоджених рядків.
  static final Lesson defaultLesson = Lesson(
    subject: 'Самостійна робота',
    teacher: 'Черговий викладач',
    type: 'Консультація',
    day: DayOfWeek.friday,
    startTime: currentSemesterDate,
    durationMinutes: 60,
    rating: 4.0,
    room: 'І-101',
    notes: 'Створено за замовчуванням',
  );

  /// Кількість збережених об'єктів у кеші фабричного конструктора.
  static int get cacheSize => _cache.length;

  /// Очищує кеш фабричного конструктора.
  static void clearCache() => _cache.clear();

  /// Унікальний ідентифікатор заняття для узагальненого сховища.
  @override
  String get id => '${day.shortName}_${startTime.toIsoSecondsString()}_$room';

  /// Об'єкт підтипу запечатаного класу [LessonActivity] відповідно до виду заняття.
  LessonActivity get activity => LessonActivity.fromTypeName(type);

  /// Гетер рядкової назви дня тижня для сумісності зі звітом.
  String get dayOfWeek => day.label;

  /// Обчислюваний гетер часу завершення заняття.
  DateTime get endTime => startTime.add(Duration(minutes: durationMinutes));

  /// Обчислюваний гетер кількості академічних годин (по 45 хв).
  double get academicHours => durationMinutes / academicHourMinutes;

  /// Обчислюваний гетер ознаки високорейтингового курсу.
  bool get isHighRated => rating >= highRatingThreshold;

  /// Обчислюваний гетер рекомендованого часу самостійної роботи за поліморфним методом [activity].
  int get recommendedSelfStudyMinutes =>
      activity.estimateSelfStudyMinutes(durationMinutes);

  /// Публічний гетер над приватним полем [_notes].
  String? get notes => _notes;

  /// Повертає форматований опис примітки (приватне `final`-поле [_notes] промотується до `String`).
  String formatNotes() {
    if (_notes != null) {
      return 'Примітка (${_notes.length} симв.): $_notes';
    }
    return 'Без додаткових приміток';
  }

  /// Єдине місце розбору CSV-рядка [line] у типізований запис [_ParsedLessonFields].
  static ({_ParsedLessonFields? fields, String? error}) _parseCsvFields(
    String line,
  ) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      return (fields: null, error: 'Порожній рядок');
    }

    final parts = trimmed.split(fieldSeparator).map((e) => e.trim()).toList();
    if (parts.length != expectedFieldsCount) {
      return (
        fields: null,
        error:
            'Неправильна кількість полів: очікувалось $expectedFieldsCount, '
            'а отримано ${parts.length}',
      );
    }

    final subject = parts[0];
    final teacher = parts[1];
    final type = parts[2];
    final rawDay = parts[3];
    final rawDate = parts[4];
    final rawDuration = parts[5];
    final rawRating = parts[6];
    final room = parts[7];

    if (subject.isEmpty ||
        teacher.isEmpty ||
        type.isEmpty ||
        rawDay.isEmpty ||
        room.isEmpty) {
      return (fields: null, error: 'Одне з текстових полів порожнє');
    }

    final day = DayOfWeek.tryParse(rawDay);
    if (day == null) {
      return (fields: null, error: 'Невідомий день тижня: "$rawDay"');
    }

    final startTime = DateTime.tryParse(rawDate);
    if (startTime == null || startTime.toIsoSecondsString() != rawDate) {
      return (fields: null, error: 'Некоректна дата початку: "$rawDate"');
    }

    final durationMinutes = int.tryParse(rawDuration);
    if (durationMinutes == null || durationMinutes <= 0) {
      return (
        fields: null,
        error: 'Нечислове значення тривалості: "$rawDuration"',
      );
    }

    final rating = double.tryParse(rawRating);
    if (rating == null) {
      return (fields: null, error: 'Нечислове значення оцінки: "$rawRating"');
    }

    return (
      fields: (
        subject: subject,
        teacher: teacher,
        type: type,
        day: day,
        startTime: startTime,
        durationMinutes: durationMinutes,
        rating: rating,
        room: room,
      ),
      error: null,
    );
  }

  /// Перевіряє та повертає розібраний запис полів для конструктора `Lesson.fromCsv`.
  static _ParsedLessonFields _requireValidCsvFields(String line) {
    final (:fields, :error) = _parseCsvFields(line);
    if (fields == null) {
      throw FormatException(error ?? 'Некоректний CSV-рядок', line);
    }
    return fields;
  }

  /// Безпечно розбирає CSV-рядок [line] без винятків, повертаючи [ParseResult].
  static ParseResult tryParseCsv(String line) {
    final (:fields, :error) = _parseCsvFields(line);
    if (fields == null) {
      return (lesson: null, error: error);
    }
    return (lesson: Lesson._fromParts(fields), error: null);
  }

  /// Порівнює два заняття за основними атрибутами слота розкладу.
  ///
  /// Приватне поле [_notes] свідомо не враховується у `==` та [hashCode],
  /// оскільки особиста примітка не змінює ідентичність навчального заняття в розкладі.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Lesson &&
          subject == other.subject &&
          teacher == other.teacher &&
          type == other.type &&
          day == other.day &&
          startTime == other.startTime &&
          durationMinutes == other.durationMinutes &&
          rating == other.rating &&
          room == other.room;

  /// Обчислює хеш-код за основними атрибутами заняття (без приватного поля [_notes]).
  @override
  int get hashCode => Object.hash(
    subject,
    teacher,
    type,
    day,
    startTime,
    durationMinutes,
    rating,
    room,
  );

  @override
  String toString() =>
      'Lesson($subject, $type, ${day.shortName}, '
      '${startTime.toScheduleFormat()}..${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}, '
      '$teacher, ауд. $room, $durationMinutes хв, рейтинг $rating)';
}

/// Результат розбору одного рядка (або розібране заняття, або текст помилки).
typedef ParseResult = ({Lesson? lesson, String? error});

/// Зведена статистика розкладу (повертається як запис для подальшої деструктуризації).
typedef ScheduleSummary = ({
  int totalCount,
  int totalMinutes,
  int selfStudyMinutes,
  double averageRating,
});
