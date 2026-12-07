import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'models.dart';
import 'repository.dart';
import 'schedule_utils.dart';

/// Стандартні HTTP-заголовки для JSON-відповідей у кодуванні UTF-8.
const Map<String, String> jsonUtf8Headers = <String, String>{
  'content-type': 'application/json; charset=utf-8',
};

/// Формує JSON-відповідь із кодом [statusCode] та заголовком UTF-8.
Response jsonResponse(int statusCode, Object payload) =>
    Response(statusCode, body: jsonEncode(payload), headers: jsonUtf8Headers);

/// Middleware для логування вхідних HTTP-запитів із методом, шляхом, статусом і часом обробки.
Middleware requestLoggingMiddleware({void Function(String message)? log}) {
  final sink = log ?? stdout.writeln;
  return (Handler innerHandler) => (Request request) async {
    final watch = Stopwatch()..start();
    final response = await innerHandler(request);
    watch.stop();
    final query = request.requestedUri.hasQuery
        ? '?${request.requestedUri.query}'
        : '';
    sink(
      '[HTTP] ${request.method} /${request.url.path}$query -> '
      '${response.statusCode} (${watch.elapsedMilliseconds} ms)',
    );
    return response;
  };
}

/// Створює маршрутизатор `shelf_router` для операцій із розкладом у [repository].
///
/// Підтримувані маршрути:
/// - `GET /items` — повертає список занять із фільтрацією за `day`, `teacher`, `type`;
/// - `GET /items/<id>` — повертає одне заняття або `404 Not Found`;
/// - `POST /items` — перевіряє та додає нове заняття (`201 Created` або `400 Bad Request`).
Router buildScheduleRouter(AsyncRepository<Lesson> repository) {
  final router = Router(
    notFoundHandler: (Request request) => jsonResponse(404, <String, Object?>{
      'error': 'Маршрут не знайдено',
      'path': '/${request.url.path}',
    }),
  );

  router.get('/items', (Request request) async {
    final params = request.url.queryParameters;
    final dayFilter = params['day'];
    final teacherFilter = params['teacher'];
    final typeFilter = params['type'];

    DayOfWeek? targetDay;
    if (dayFilter != null && dayFilter.trim().isNotEmpty) {
      targetDay = DayOfWeek.tryParse(dayFilter);
      if (targetDay == null) {
        return jsonResponse(400, <String, Object?>{
          'error': 'Невідомий день тижня у параметрі day: "$dayFilter"',
        });
      }
    }

    var lessons = await repository.loadAll();
    if (targetDay != null) {
      lessons = lessons.where((lesson) => lesson.day == targetDay).toList();
    }
    if (teacherFilter != null && teacherFilter.trim().isNotEmpty) {
      lessons = lessons.where(makeTeacherFilter(teacherFilter)).toList();
    }
    if (typeFilter != null && typeFilter.trim().isNotEmpty) {
      final normalizedType = typeFilter.trim().toLowerCase();
      lessons = lessons
          .where((lesson) => lesson.type.toLowerCase() == normalizedType)
          .toList();
    }

    lessons = sortByStartTime(lessons);
    return jsonResponse(200, <String, Object?>{
      'count': lessons.length,
      'items': lessons.map((lesson) => lesson.toJson()).toList(),
    });
  });

  router.get('/items/<id>', (Request request, String id) async {
    final decodedId = Uri.decodeComponent(id);
    final lesson = await repository.load(decodedId);
    if (lesson == null) {
      return jsonResponse(404, <String, Object?>{
        'error': 'Заняття з таким ідентифікатором не знайдено',
        'id': decodedId,
      });
    }
    return jsonResponse(200, lesson.toJson());
  });

  router.post('/items', (Request request) async {
    final rawBody = await request.readAsString(utf8);
    if (rawBody.trim().isEmpty) {
      return jsonResponse(400, <String, Object?>{
        'error': 'Тіло запиту не може бути порожнім',
      });
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } on FormatException catch (error) {
      return jsonResponse(400, <String, Object?>{
        'error': 'Некоректний JSON у тілі запиту',
        'details': error.message,
      });
    }

    if (decoded is! Map<String, Object?>) {
      return jsonResponse(400, <String, Object?>{
        'error': 'Очікувався JSON-об\'єкт із полями заняття',
      });
    }

    final Lesson lesson;
    try {
      lesson = Lesson.fromJson(decoded);
    } on FormatException catch (error) {
      return jsonResponse(400, <String, Object?>{
        'error': 'Некоректні дані заняття',
        'details': error.message,
      });
    } on TypeError catch (error) {
      return jsonResponse(400, <String, Object?>{
        'error': 'Невідповідний тип або відсутнє обов\'язкове поле',
        'details': error.toString(),
      });
    }

    final validationErrors = validateLesson(lesson);
    if (validationErrors.isNotEmpty) {
      return jsonResponse(400, <String, Object?>{
        'error': 'Заняття не пройшло доменну валідацію',
        'details': validationErrors,
      });
    }

    await repository.save(lesson);
    return jsonResponse(201, <String, Object?>{
      'message': 'Заняття успішно додано',
      'item': lesson.toJson(),
    });
  });

  return router;
}

/// Повертає готовий `shelf` [Handler] із middleware логування та маршрутизатором.
Handler buildScheduleHandler(
  AsyncRepository<Lesson> repository, {
  void Function(String message)? log,
}) {
  final router = buildScheduleRouter(repository);
  return const Pipeline()
      .addMiddleware(requestLoggingMiddleware(log: log))
      .addHandler(router.call);
}
