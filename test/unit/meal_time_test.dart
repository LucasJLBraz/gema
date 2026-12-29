import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:gema/features/meals/logic/meal_time.dart';

Uint8List _jpeg({String? original}) {
  final image = img.Image(width: 4, height: 4);
  if (original != null) {
    image.exif.exifIfd.data[0x9003] = img.IfdValueAscii(original);
  }
  return Uint8List.fromList(img.encodeJpg(image));
}

void main() {
  final now = DateTime(2026, 12, 28, 14, 30);

  group('parseExifDateTime', () {
    test('reads yyyy:MM:dd HH:mm:ss as local time', () {
      final t = parseExifDateTime('2026:12:27 12:41:05');
      expect(t, DateTime(2026, 12, 27, 12, 41, 5));
      expect(t!.isUtc, isFalse);
    });

    test('tolerates trailing NUL and spaces', () {
      expect(
        parseExifDateTime(' 2026:12:27 12:41:05\u0000 '),
        DateTime(2026, 12, 27, 12, 41, 5),
      );
    });

    for (final bad in [
      null,
      '',
      'garbage',
      '0000:00:00 00:00:00',
      '2026:13:01 10:00:00',
      '2026:02:30 10:00:00',
      '2026:12:27 24:00:00',
      '2026:12:27 12:61:00',
      '2026-12-27 12:41:05',
      '2026:12:27',
    ]) {
      test('rejects malformed "$bad"', () {
        expect(parseExifDateTime(bad), isNull);
      });
    }
  });

  group('acceptPhotoTime', () {
    test('accepts a time in the past within 7 days', () {
      final t = DateTime(2026, 12, 27, 12, 41);
      expect(acceptPhotoTime(t, now), t);
    });

    test('accepts exactly now and exactly 7 days ago', () {
      expect(acceptPhotoTime(now, now), now);
      final edge = now.subtract(const Duration(days: 7));
      expect(acceptPhotoTime(edge, now), edge);
    });

    test('rejects the future', () {
      expect(acceptPhotoTime(now.add(const Duration(minutes: 1)), now), isNull);
    });

    test('rejects older than 7 days', () {
      final old = now.subtract(const Duration(days: 7, seconds: 1));
      expect(acceptPhotoTime(old, now), isNull);
    });

    test('null stays null', () {
      expect(acceptPhotoTime(null, now), isNull);
    });
  });

  group('isValidMealTime', () {
    test('rejects future, accepts now and past', () {
      expect(
        isValidMealTime(now.add(const Duration(seconds: 1)), now),
        isFalse,
      );
      expect(isValidMealTime(now, now), isTrue);
      expect(isValidMealTime(DateTime(2026, 12, 1), now), isTrue);
    });
  });

  group('labels', () {
    test('formatMealTime pads hours and minutes', () {
      expect(formatMealTime(DateTime(2026, 1, 1, 7, 5)), '07:05');
      expect(formatMealTime(DateTime(2026, 1, 1, 13, 5)), '13:05');
    });

    test('mealDayLabel says hoje, ontem or the date', () {
      expect(mealDayLabel(DateTime(2026, 12, 28, 0, 1), now), 'hoje');
      expect(mealDayLabel(DateTime(2026, 12, 27, 23, 59), now), 'ontem');
      expect(mealDayLabel(DateTime(2026, 12, 26, 12), now), '26/12');
    });

    test('mealDayLabel handles a month boundary', () {
      final first = DateTime(2026, 3, 1, 9);
      expect(mealDayLabel(DateTime(2026, 2, 28, 20), first), 'ontem');
    });
  });

  group('photoTimeLabel', () {
    test('today shows only the time', () {
      expect(
        photoTimeLabel(DateTime(2026, 12, 28, 12, 41), now),
        'Hora da foto: 12:41',
      );
    });

    test('another day shows the day first', () {
      expect(
        photoTimeLabel(DateTime(2026, 12, 27, 12, 41), now),
        'Hora da foto: ontem, 12:41',
      );
      expect(
        photoTimeLabel(DateTime(2026, 12, 24, 8, 5), now),
        'Hora da foto: 24/12, 08:05',
      );
    });
  });

  group('defaultMealTimeForDay', () {
    test('today starts at the current minute', () {
      final at = DateTime(2026, 12, 28, 14, 30, 45, 123);
      expect(
        defaultMealTimeForDay(DateTime(2026, 12, 28), at),
        DateTime(2026, 12, 28, 14, 30),
      );
    });

    test('a past day starts at noon', () {
      expect(
        defaultMealTimeForDay(DateTime(2026, 12, 20), now),
        DateTime(2026, 12, 20, 12),
      );
    });
  });

  group('exifTimeFromJpeg', () {
    test('reads DateTimeOriginal', () {
      expect(
        exifTimeFromJpeg(_jpeg(original: '2026:12:27 12:41:05')),
        DateTime(2026, 12, 27, 12, 41, 5),
      );
    });

    test('jpeg without EXIF gives null', () {
      expect(exifTimeFromJpeg(_jpeg()), isNull);
    });

    test('truncated, empty and non-jpeg bytes give null and never throw', () {
      final full = _jpeg(original: '2026:12:27 12:41:05');
      for (final cut in [0, 1, 2, 5, 20, 40]) {
        expect(
          () => exifTimeFromJpeg(Uint8List.sublistView(full, 0, cut)),
          returnsNormally,
        );
      }
      expect(exifTimeFromJpeg(Uint8List.fromList([1, 2, 3, 4, 5])), isNull);
    });
  });

  group('readPhotoTime', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('gema_exif_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('reads the time from a file on disk', () async {
      final f = File('${dir.path}/a.jpg')
        ..writeAsBytesSync(_jpeg(original: '2026:12:27 12:41:05'));
      expect(await readPhotoTime(f.path), DateTime(2026, 12, 27, 12, 41, 5));
    });

    test('missing file and garbage file give null', () async {
      expect(await readPhotoTime('${dir.path}/nope.jpg'), isNull);
      final g = File('${dir.path}/g.jpg')..writeAsStringSync('not an image');
      expect(await readPhotoTime(g.path), isNull);
    });

    test('galleryPhotoMealTime applies the accept rule', () async {
      final recent = File('${dir.path}/r.jpg')
        ..writeAsBytesSync(_jpeg(original: '2026:12:27 12:41:05'));
      final old = File('${dir.path}/o.jpg')
        ..writeAsBytesSync(_jpeg(original: '2026:11:01 12:41:05'));
      final plain = File('${dir.path}/p.jpg')..writeAsBytesSync(_jpeg());
      expect(
        await galleryPhotoMealTime(recent.path, now),
        DateTime(2026, 12, 27, 12, 41, 5),
      );
      expect(await galleryPhotoMealTime(old.path, now), isNull);
      expect(await galleryPhotoMealTime(plain.path, now), isNull);
    });

    test('only the header is read from a large file', () async {
      final bytes = BytesBuilder()
        ..add(_jpeg(original: '2026:12:27 12:41:05'))
        ..add(Uint8List(2 * 1024 * 1024));
      final f = File('${dir.path}/big.jpg')..writeAsBytesSync(bytes.toBytes());
      expect(await readPhotoTime(f.path), DateTime(2026, 12, 27, 12, 41, 5));
    });
  });
}
