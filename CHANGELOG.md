## 1.0.0

- Переведено проєкт на канонічну структуру пакета (`lib/group_schedule.dart` як фасад, реалізація в `lib/src/`, тонкі точки входу в `bin/group_schedule.dart` і `bin/server.dart`).
- Додано ручну JSON-серіалізацію (`Lesson.toJson` / `Lesson.fromJson`), файлове сховище на базі `package:path` та потокове читання великих CSV-файлів через `File.openRead`.
- Реалізовано клієнт відкритого REST API (`package:http`) із закриттям клієнта у `finally` та обробкою трьох рівнів мережевих збоїв.
- Реалізовано CLI-утиліту на базі `package:args` із командами `list`, `export`, `stream`, `fetch` та довідкою `--help`.
- Додано HTTP-сервіс на базі `shelf` і `shelf_router` (`GET /items`, `GET /items/<id>`, `POST /items`), middleware логування та UTF-8 заголовки.
- Виправлено `benchmarkScheduleIsolate` (явне повернення `mainDigest`, `workerDigest`, `digestsMatch`) та розширено набір модульних тестів до 22 тестів (включно з `MockClient`).

## 0.3.0

- Лабораторна робота №3: додано `AsyncRepository<T>`, потоки `Stream` (`watchAll`, `StreamController`, конвеєр подій), обчислення в `Isolate.run` та перші модульні тести.

## 0.2.0

- Лабораторна робота №2: додано ієрархію класів (`LessonActivity`, `AcademicEvent`, `ExamSession`), домішку `RoomValidationMixin`, перелічення `DayOfWeek`, розширення та узагальнене сховище `Repository<T>`.

## 0.1.0

- Лабораторна робота №1: початкова консольна програма для розбору CSV-рядків розкладу, валідації, агрегації та формування текстового звіту.
