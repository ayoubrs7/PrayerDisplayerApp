import 'dart:math' as math;

import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class AnnualPrayerSchedule {
  AnnualPrayerSchedule._(this.beginPacket, this.dayPackets);

  final List<int> beginPacket;
  final List<List<int>> dayPackets;

  static const _prayers = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
  static final _clock = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)(?: \(([^)]+)\))?$');
  static final _gregorianDate = RegExp(r'^(\d{2})-(\d{2})-(\d{4})$');

  static Future<AnnualPrayerSchedule> prepare({
    required DateTime now,
    required Future<List<Map<String, dynamic>>> Function(DateTime month)
        fetchMonth,
  }) async {
    final utc = now.toUtc();
    final seedMonth = DateTime.utc(utc.year, utc.month);
    final seed = await fetchMonth(seedMonth);
    final zoneName = seed.firstOrNull?['meta']?['timezone'];
    if (zoneName is! String || zoneName.isEmpty) {
      throw const FormatException('Missing schedule timezone.');
    }
    tz_data.initializeTimeZones();
    final zone = tz.getLocation(zoneName);
    final local = tz.TZDateTime.from(now, zone);

    // UTC midnights here represent calendar dates, independent of DST.
    final first = DateTime.utc(local.year, local.month, local.day);
    final anniversaryYear = first.year + 1;
    final lastDayOfAnniversaryMonth =
        DateTime.utc(anniversaryYear, first.month + 1, 0).day;
    final end = DateTime.utc(anniversaryYear, first.month,
        math.min(first.day, lastDayOfAnniversaryMonth));
    final count = end.difference(first).inDays;
    final firstDay = first.difference(DateTime.utc(1970)).inDays;
    if (count < 1 || count > 366 || firstDay < 1 || firstDay > 0xffff) {
      throw const FormatException(
          'Schedule dates are outside the device range.');
    }

    final packets = <List<int>>[];
    var date = first;
    while (date.isBefore(end)) {
      final month = DateTime.utc(date.year, date.month);
      final rows = month == seedMonth ? seed : await fetchMonth(month);
      final nextMonth = DateTime.utc(month.year, month.month + 1);
      final byDate = <DateTime, Map<String, dynamic>>{};
      for (final row in rows) {
        final rowDate = _parseDate(row['date']?['gregorian']?['date']);
        if (rowDate.isBefore(month) ||
            !rowDate.isBefore(nextMonth) ||
            byDate.containsKey(rowDate)) {
          throw FormatException(
              'Unexpected or duplicate schedule date $rowDate.');
        }
        byDate[rowDate] = row;
      }
      while (date.isBefore(nextMonth) && date.isBefore(end)) {
        final row = byDate[date];
        if (row == null || row['meta']?['timezone'] != zoneName) {
          throw FormatException('Missing or inconsistent schedule for $date.');
        }
        packets.add(List<int>.unmodifiable([
          0x71,
          ..._littleEndian(packets.length, 2),
          for (final prayer in _prayers)
            ..._littleEndian(
                _encodePrayer(date, zone, row['timings']?[prayer]), 3),
        ]));
        date = date.add(const Duration(days: 1));
      }
    }

    return AnnualPrayerSchedule._(
      List<int>.unmodifiable(
          [0x70, ..._littleEndian(count, 2), ..._littleEndian(firstDay, 2)]),
      List<List<int>>.unmodifiable(packets),
    );
  }

  static List<int> commitPacket(DateTime time) => _clockPacket(0x72, time);

  static List<int> clockSyncPacket(DateTime time) => _clockPacket(0x73, time);

  static List<int> _clockPacket(int opcode, DateTime time) {
    final seconds = time.millisecondsSinceEpoch ~/ 1000;
    if (seconds < 0 || seconds > 0xffffffff) {
      throw const FormatException('Current time is outside the device range.');
    }
    return [opcode, ..._littleEndian(seconds, 4)];
  }

  static DateTime _parseDate(dynamic value) {
    final match = value is String ? _gregorianDate.firstMatch(value) : null;
    if (match == null) throw const FormatException('Invalid schedule date.');
    final day = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final year = int.parse(match[3]!);
    final result = DateTime.utc(year, month, day);
    if (result.month != month || result.day != day) {
      throw FormatException('Invalid schedule date $value.');
    }
    return result;
  }

  static int _encodePrayer(DateTime date, tz.Location zone, dynamic value) {
    final match = value is String ? _clock.firstMatch(value) : null;
    if (match == null) throw FormatException('Invalid prayer time for $date.');
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    final local =
        tz.TZDateTime(zone, date.year, date.month, date.day, hour, minute);
    if (local.day != date.day || local.hour != hour || local.minute != minute) {
      throw FormatException('Invalid local prayer time for $date.');
    }
    var offset = local.timeZoneOffset.inMinutes;
    // Use the API's abbreviation to distinguish repeated times during fall-back.
    final abbreviation = match[3];
    if (abbreviation != null && abbreviation != local.timeZoneName) {
      final wallTime =
          DateTime.utc(date.year, date.month, date.day, hour, minute)
              .millisecondsSinceEpoch;
      for (final candidate in zone.zones) {
        if (candidate.abbreviation == abbreviation &&
            zone.timeZone(wallTime - candidate.offset).offset ==
                candidate.offset) {
          offset = candidate.offset ~/ Duration.millisecondsPerMinute;
          break;
        }
      }
    }
    if (offset < -840 || offset > 840) {
      throw FormatException(
          'Prayer offset is outside the device range for $date.');
    }
    return ((offset + 1024) << 11) | (hour * 60 + minute);
  }

  static List<int> _littleEndian(int value, int bytes) => [
        for (var i = 0; i < bytes; i++) (value >> (8 * i)) & 0xff,
      ];
}
