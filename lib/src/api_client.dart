import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Базовий виняток клієнта зовнішнього REST API розкладу.
sealed class ScheduleApiException implements Exception {
  /// Створює виняток із текстом [message].
  const ScheduleApiException(this.message);

  /// Пояснення причини збою.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Рівень 1 збою мережі: відсутність з'єднання, DNS-помилка, таймаут або розрив каналу.
final class ApiConnectionException extends ScheduleApiException {
  /// Створює виняток з'єднання з поясненням [message] та першопричиною [cause].
  const ApiConnectionException(super.message, {this.cause});

  /// Оригінальна помилка транспорту (`SocketException`, `ClientException`, `TimeoutException`).
  final Object? cause;
}

/// Рівень 2 збою мережі: сервер повернув не-2xx код стану HTTP.
final class ApiStatusException extends ScheduleApiException {
  /// Створює виняток неуспішного HTTP-статусу [statusCode] для адреси [uri].
  const ApiStatusException({
    required this.statusCode,
    required this.uri,
    required String message,
  }) : super(message);

  /// Код стану HTTP, отриманий від сервера.
  final int statusCode;

  /// Адреса запиту, що повернула помилку.
  final Uri uri;
}

/// Рівень 3 збою мережі: тіло відповіді не є валідним JSON або має неочікувану схему.
final class ApiPayloadException extends ScheduleApiException {
  /// Створює виняток некоректного тіла відповіді з поясненням [message].
  const ApiPayloadException(super.message, {this.cause});

  /// Першопричина помилки розбору (`FormatException` або `TypeError`).
  final Object? cause;
}

/// HTTP-клієнт для завантаження гостьових семінарів із відкритого REST API.
///
/// За замовчуванням звертається до відкритого ендпоінту JSONPlaceholder
/// (`https://jsonplaceholder.typicode.com/posts`), який не потребує API-ключа,
/// та відображає отримані записи у доменні об'єкти [Lesson].
class ScheduleApiClient {
  /// Створює клієнт із базовою адресою [baseUri] та таймаутом [timeout].
  ///
  /// Параметр [client] дозволяє підставити `MockClient` у модульних тестах.
  /// Якщо [client] не передано, тимчасовий [http.Client] створюється на час
  /// запиту й обов'язково закривається у блоці `finally`.
  ScheduleApiClient({
    http.Client? client,
    Uri? baseUri,
    this.timeout = const Duration(seconds: 10),
  }) : _externalClient = client,
       baseUri =
           baseUri ?? Uri.parse('https://jsonplaceholder.typicode.com/posts');

  /// Базова адреса відкритого REST API.
  final Uri baseUri;

  /// Граничний час очікування відповіді від сервера.
  final Duration timeout;

  final http.Client? _externalClient;

  /// Виконує GET-запит до відкритого API та повертає список занять [Lesson].
  ///
  /// Обробляє три рівні збоїв мережі:
  /// 1. Збій з'єднання ([ApiConnectionException]);
  /// 2. Не-2xx HTTP-статус ([ApiStatusException]);
  /// 3. Некоректне тіло JSON або порушення типів полів ([ApiPayloadException]).
  Future<List<Lesson>> fetchGuestSeminars({int limit = 5}) async {
    if (limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Має бути більше нуля');
    }

    final uri = baseUri.replace(
      queryParameters: <String, String>{
        ...baseUri.queryParameters,
        '_limit': '$limit',
      },
    );

    final ownsClient = _externalClient == null;
    final client = _externalClient ?? http.Client();

    try {
      final http.Response response;
      try {
        response = await client
            .get(
              uri,
              headers: const <String, String>{'Accept': 'application/json'},
            )
            .timeout(timeout);
      } on SocketException catch (error) {
        throw ApiConnectionException(
          'Не вдалося підключитися до ${uri.host}: ${error.message}',
          cause: error,
        );
      } on http.ClientException catch (error) {
        throw ApiConnectionException(
          'Помилка HTTP-клієнта під час звернення до $uri: ${error.message}',
          cause: error,
        );
      } on TimeoutException catch (error) {
        throw ApiConnectionException(
          'Перевищено час очікування відповіді (${timeout.inSeconds} с) від $uri',
          cause: error,
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiStatusException(
          statusCode: response.statusCode,
          uri: uri,
          message:
              'Сервер повернув статус HTTP ${response.statusCode} для $uri',
        );
      }

      final Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException catch (error) {
        throw ApiPayloadException(
          'Відповідь сервера не є коректним JSON: ${error.message}',
          cause: error,
        );
      }

      if (decoded is! List<Object?>) {
        throw const ApiPayloadException(
          'Очікувався JSON-масив публікацій від API',
        );
      }

      final lessons = <Lesson>[];
      for (var i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is! Map<String, Object?>) {
          throw ApiPayloadException(
            'Елемент #$i відповіді API не є JSON-об\'єктом',
          );
        }
        lessons.add(_mapPostToLesson(item, i));
      }
      return lessons;
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  /// Перетворює об'єкт із відповіді JSONPlaceholder у доменну модель [Lesson].
  Lesson _mapPostToLesson(Map<String, Object?> json, int index) {
    try {
      final postId = json['id'] as int;
      final userId = json['userId'] as int;
      final rawTitle = (json['title'] as String).trim();
      final rawBody = (json['body'] as String).trim();

      if (rawTitle.isEmpty) {
        throw ApiPayloadException('Порожнє поле title в елементі #$index');
      }

      final normalizedTitle = rawTitle[0].toUpperCase() + rawTitle.substring(1);
      final compactBody = rawBody.replaceAll(RegExp(r'\s+'), ' ');
      final shortNotes = compactBody.length > 80
          ? '${compactBody.substring(0, 77)}...'
          : compactBody;

      final day =
          DayOfWeek.values[(postId - 1).abs() % DayOfWeek.values.length];
      final slotStart = DateTime(
        2026,
        10,
        19 + (day.weekdayNumber - 1),
        10 + (index % 4) * 2,
        0,
      );
      final roomNumber = 201 + ((postId * 7) % 80);
      final rating = 4.0 + ((postId % 10) * 0.1);

      return Lesson(
        subject: 'Гостьова лекція: $normalizedTitle',
        teacher: 'Гостьовий лектор #$userId',
        type: 'Лекція',
        day: day,
        startTime: slotStart,
        durationMinutes: 90,
        rating: rating > maxCourseRating ? maxCourseRating : rating,
        room: 'І-$roomNumber',
        notes: shortNotes.isEmpty ? null : shortNotes,
      );
    } on TypeError catch (error) {
      throw ApiPayloadException(
        'Неправильний тип поля в елементі #$index відповіді API: $error',
        cause: error,
      );
    }
  }
}
