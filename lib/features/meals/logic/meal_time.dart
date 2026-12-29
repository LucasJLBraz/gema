import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A gallery photo older than this does not set the meal time.
const photoTimeMaxAge = Duration(days: 7);

// EXIF sits in the first APP1 segment (64 KB at most) near the file start.
const _exifHeaderBytes = 128 * 1024;
const _tagDateTimeOriginal = 0x9003;

String _two(int n) => n.toString().padLeft(2, '0');

/// "13:05".
String formatMealTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// "hoje", "ontem" or "26/12".
String mealDayLabel(DateTime t, DateTime now) {
  final day = DateTime(t.year, t.month, t.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  if (diff == 0) return 'hoje';
  if (diff == 1) return 'ontem';
  return '${_two(t.day)}/${_two(t.month)}';
}

/// "Hora da foto: 12:41", with the day first when it is not today.
String photoTimeLabel(DateTime t, DateTime now) {
  final day = mealDayLabel(t, now);
  return 'Hora da foto: ${day == 'hoje' ? '' : '$day, '}${formatMealTime(t)}';
}

/// Where a meal added to [day] starts: the current minute for today, noon for
/// a past day.
DateTime defaultMealTimeForDay(DateTime day, DateTime now) {
  final sameDay =
      day.year == now.year && day.month == now.month && day.day == now.day;
  return sameDay
      ? DateTime(now.year, now.month, now.day, now.hour, now.minute)
      : DateTime(day.year, day.month, day.day, 12);
}

/// A meal cannot have been eaten in the future.
bool isValidMealTime(DateTime t, DateTime now) => !t.isAfter(now);

/// [photoTime] when it can stand for the meal time (not in the future, at most
/// [photoTimeMaxAge] old), otherwise `null`.
DateTime? acceptPhotoTime(DateTime? photoTime, DateTime now) {
  if (photoTime == null || !isValidMealTime(photoTime, now)) return null;
  return now.difference(photoTime) > photoTimeMaxAge ? null : photoTime;
}

final _exifDateTime = RegExp(
  r'^(\d{4}):(\d{2}):(\d{2}) (\d{2}):(\d{2}):(\d{2})$',
);

/// EXIF "yyyy:MM:dd HH:mm:ss" as local time. `null` when malformed or not a
/// real date (cameras write "0000:00:00 00:00:00" when the clock was unset).
DateTime? parseExifDateTime(String? raw) {
  final m = _exifDateTime.firstMatch(
    raw?.replaceAll('\u0000', '').trim() ?? '',
  );
  if (m == null) return null;
  final [y, mo, d, h, mi, s] = [
    for (var i = 1; i <= 6; i++) int.parse(m.group(i)!),
  ];
  final t = DateTime(y, mo, d, h, mi, s);
  // DateTime rolls invalid fields over (Feb 30 becomes Mar 2).
  final exact = t.year == y && t.month == mo && t.day == d;
  return exact && y > 0 && h < 24 && mi < 60 && s < 60 ? t : null;
}

/// DateTimeOriginal of a JPEG (its first bytes are enough), or `null`. Never
/// throws on truncated or malformed data.
DateTime? exifTimeFromJpeg(Uint8List bytes) {
  try {
    final value = img.decodeJpgExif(bytes)?.exifIfd[_tagDateTimeOriginal];
    return parseExifDateTime(value?.toString());
  } catch (_) {
    return null;
  }
}

/// EXIF date of the photo at [path]. Reads only the file header, so a large
/// photo does not stall the UI. `null` for no EXIF, an unreadable file or
/// another format.
Future<DateTime?> readPhotoTime(String path) async {
  try {
    final file = await File(path).open();
    try {
      return exifTimeFromJpeg(await file.read(_exifHeaderBytes));
    } finally {
      await file.close();
    }
  } catch (_) {
    return null;
  }
}

/// Meal time for a photo picked from the gallery: its EXIF date when
/// [acceptPhotoTime] takes it, otherwise `null` (the meal is "now").
Future<DateTime?> galleryPhotoMealTime(String path, DateTime now) async =>
    acceptPhotoTime(await readPhotoTime(path), now);
