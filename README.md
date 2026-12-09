# Лабораторна робота №4 — Розклад занять групи (Варіант 4)

Проєкт з дисципліни «Програмування мовою Dart» (варіант 4, номер у списку збірної групи — 19: `19 % 15 = 4`).
Предметна область: **Розклад занять групи** (`дисципліна, викладач, тип, день тижня, час початку, тривалість, рейтинг курсу, аудиторія`).

## Архітектура та структура пакета

У лабораторній роботі №4 проєкт переведено на канонічну структуру Dart-пакета з публічним фасадом, внутрішньою реалізацією та тонкими точками входу:

- `lib/group_schedule.dart` — публічний фасад бібліотеки, який реекспортує публічний API із внутрішніх модулів `lib/src/`.
- `lib/src/models.dart` — доменні моделі (`Lesson`, `DayOfWeek`, `LessonActivity`, `AcademicEvent`, `ExamSession`, `RoomValidationMixin`), розширення та ручна JSON-серіалізація `toJson()` / `Lesson.fromJson(...)` з явним приведенням типів без кодогенерації.
- `lib/src/schedule_utils.dart` — вхідні дані, валідація діапазонів, функціональні конвеєри колекцій, сортування, замикання та побудова текстового звіту.
- `lib/src/repository.dart` — синхронне `Repository<T>`, асинхронне `AsyncRepository<T>`, потоки `Stream` (`watchAll`, `StreamController`, конвеєр подій) та ізольовані обчислення через `Isolate.run`.
- `lib/src/storage.dart` — збереження й завантаження розкладу в JSON через `package:path` (`p.join`) та потокове читання великих CSV-файлів через `File.openRead().transform(utf8.decoder).transform(const LineSplitter())`.
- `lib/src/api_client.dart` — клієнт відкритого REST API (`jsonplaceholder.typicode.com/posts`, без API-ключа) на базі `package:http` із закриттям `http.Client` у `finally` та окремою обробкою трьох рівнів збоїв (`ApiConnectionException`, `ApiStatusException`, `ApiPayloadException`).
- `lib/src/cli.dart` — консольний інтерфейс на базі `package:args` (команди `list`, `export`, `stream`, `fetch`, опції `--day`, `--teacher`, `--top`, `--from-json`, `--data-dir`, `--output`, `--file`, `--generate`, `--limit`, `--save`, `--help`), виведення помилок у `stderr` і повернення кодів завершення.
- `lib/src/server.dart` — обробники HTTP-сервісу на базі `shelf` та `shelf_router` (`GET /items` із фільтрацією, `GET /items/<id>` із `404`, `POST /items` із `201`/`400`), middleware логування запитів та заголовок `content-type: application/json; charset=utf-8`.
- `bin/group_schedule.dart` — тонка точка входу CLI-утиліти (тільки виклик `runCli(arguments)` та встановлення `exitCode`).
- `bin/server.dart` — тонка точка входу HTTP-сервера (тільки розбір `--host`/`--port`, наповнення сховища й запуск `shelf_io.serve`).
- `test/group_schedule_test.dart` — набір із 22 модульних тестів (`package:test`), включно з `MockClient` для перевірки мережевих помилок і тестами HTTP-обробників `shelf`.

## Прийняті рішення та виправлення зауважень ЛР №3

1. **Пояснення вибору `Future`, `Stream` та `Isolate` (усунення зауваження до ЛР №3):**
   - Методи сховища (`save`, `load`, `loadAll`, `delete`) повертають `Future`, тому що кожна така операція дає один завершений результат після асинхронного очікування (імітація звернення до диска чи БД).
   - Метод `watchAll` повертає `Stream`, бо елементи розкладу надходять послідовно у часі й можуть читатися ліниво по одному без формування великого буфера заздалегідь.
   - Функцію `computeScheduleHeavyDigest` винесено в `Isolate.run`, оскільки вона виконує тривалий синхронний CPU-цикл: у головному ізоляті такий цикл заблокував би event loop (а отже й обробку таймерів чи HTTP-запитів). Також виправлено `benchmarkScheduleIsolate`: тепер він явно повертає `mainDigest`, `workerDigest` і булевий прапорець `digestsMatch`, що прямо показує збіг результатів.
2. **Файли, JSON і потокове читання:**
   - Методи `Lesson.toJson()` та `Lesson.fromJson(Map<String, Object?>)` реалізовані вручну з явними приведеннями (`as String`, `as int`, `(json['rating'] as num).toDouble()`), без `build_runner` і кодогенерації.
   - Усі файлові шляхи складаються через `p.join(...)` із `package:path`, щоб уникнути хардкоду роздільників `\` або `/`.
   - Великі CSV-файли читаються рядками через `File.openRead()` без завантаження всього файлу в оперативну пам'ять.
3. **Обробка помилок REST API на трьох рівнях:**
   - Рівень 1 (`ApiConnectionException`): відсутність мережі, DNS-помилка, таймаут або `http.ClientException`.
   - Рівень 2 (`ApiStatusException`): будь-який HTTP-статус поза діапазоном `200..299` (наприклад, `404` чи `503`).
   - Рівень 3 (`ApiPayloadException`): невалідний JSON або порушення очікуваних типів полів у тілі відповіді.

## Обґрунтування щодо `!`, `late` та `dynamic`

У всьому коді проєкту (`lib/`, `bin/`, `test/`) **немає жодного оператора `!`, ключового слова `late` чи явного типу `dynamic`**:
- При розборі JSON значення після `jsonDecode` приймається як `Object?`, після чого перевіряється через `is List<Object?>` та `is Map<String, Object?>`, а поля дістаються явними приведеннями типів.
- У тестах та сервісах усі змінні отримують коректні початкові значення при оголошенні або передаються через параметри конструктора, тому `late` ніде не знадобився.
- Усі звернення до nullable-полів захищені перевірками на `null` або оператором `??`.

## Використані пакети з `pub.dev`

У `dependencies` (потрібні під час роботи самої програми та бібліотеки):
- **`path` (`^1.9.1`)** — кросплатформне формування та розбір файлових шляхів (`p.join`, `p.basename`, `p.isAbsolute`). Альтернатива — ручна конкатенація рядків із `Platform.pathSeparator`, але вона схильна до помилок із зайвими або відсутніми слешами.
- **`args` (`^2.7.0`)** — розбір команд, прапорців та опцій CLI з автоматичною генерацією довідки `--help`. Альтернатива — ручний цикл по `List<String> arguments`, який швидко стає громіздким і погано обробляє скорочені прапорці.
- **`http` (`^1.6.0`)** — високорівневий HTTP-клієнт із підтримкою `http.Client` та вбудованого `MockClient` (`package:http/testing.dart`) для тестування без реальної мережі. Альтернатива — `dart:io` `HttpClient` (низькорівневий, складніший у тестуванні) або `dio` (надлишковий для простого GET-клієнта).
- **`shelf` (`^1.4.3`)** — легкий офіційний каркас HTTP-сервера з композицією `Pipeline` і `Middleware`. Альтернатива — голий `dart:io` `HttpServer` (вимагає вручну писати маршрутизацію та ланцюжки проміжних обробників).
- **`shelf_router` (`^1.1.5`)** — декларативна маршрутизація для `shelf` із параметрами шляху виду `/items/<id>`. Альтернатива — ручний розбір `request.url.pathSegments` через `switch`/`if`.

У `dev_dependencies` (потрібні лише на етапі розробки й перевірки, тому не потрапляють у залежності споживачів бібліотеки та не збільшують фінальний реліз):
- **`lints` (`^6.0.0`)** — рекомендований набір правил статичного аналізатора від команди Dart (`package:lints/recommended.yaml`). Альтернатива — `very_good_analysis`.
- **`test` (`^1.25.0`)** — стандартний фреймворк модульного тестування (`dart test`). Альтернатива — ручні скрипти з `assert`, які не підтримують асинхронні матчери та ізольований запуск тестів.

## Як запустити

### 1. Встановлення залежностей, аналіз і тести

```bash
dart pub get
dart analyze
dart test
```

### 2. Консольна утиліта (CLI)

```bash
dart run bin/group_schedule.dart --help
dart run bin/group_schedule.dart list --day Пн
dart run bin/group_schedule.dart export
dart run bin/group_schedule.dart list --from-json --top 3
dart run bin/group_schedule.dart stream --generate --repeats 200
dart run bin/group_schedule.dart fetch --limit 5 --save
```

### 3. HTTP-сервіс (`shelf`)

```bash
dart run bin/server.dart --port 8080
```

Приклади запитів (в окремому терміналі):

```bash
curl "http://localhost:8080/items"
curl "http://localhost:8080/items?teacher=Баличев"
curl "http://localhost:8080/items/unknown_id"
```

### 4. Компіляція у виконуваний файл

```bash
dart compile exe bin/group_schedule.dart -o build/group_schedule.exe
./build/group_schedule.exe --help
```
