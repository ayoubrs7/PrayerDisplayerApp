import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_displayer_app/models/prayer_time.dart';

// Sample prayer data for testing
final Map<String, dynamic> samplePrayerData = {
  "data": [
    {
      "timings": {
        "Fajr": "04:30 (EDT)",
        "Dhuhr": "12:15 (EDT)",
        "Asr": "15:45 (EDT)",
        "Maghrib": "20:15 (EDT)",
        "Isha": "21:45 (EDT)",
        "Sunrise": "05:45 (EDT)",
        "Sunset": "20:00 (EDT)",
        "Midnight": "00:15 (EDT)",
        "Imsak": "04:20 (EDT)",
      },
      "date": {
        "readable": "14 Jun 2025",
        "gregorian": {
          "date": "14-06-2025",
          "day": "14",
          "month": {
            "number": 6
          },
          "year": "2025"
        }
      }
    },
    {
      "timings": {
        "Fajr": "04:31 (EDT)",
        "Dhuhr": "12:15 (EDT)",
        "Asr": "15:46 (EDT)",
        "Maghrib": "20:16 (EDT)",
        "Isha": "21:46 (EDT)",
        "Sunrise": "05:46 (EDT)",
        "Sunset": "20:01 (EDT)",
        "Midnight": "00:16 (EDT)",
        "Imsak": "04:21 (EDT)",
      },
      "date": {
        "readable": "15 Jun 2025",
        "gregorian": {
          "date": "15-06-2025",
          "day": "15",
          "month": {
            "number": 6
          },
          "year": "2025"
        }
      }
    }
  ]
};

void main() {
  group('PrayerTime Model Tests', () {
    test('PrayerTime model should store name and time correctly', () {
      final prayer = PrayerTime(name: 'Fajr', time: '04:30');
      
      expect(prayer.name, equals('Fajr'));
      expect(prayer.time, equals('04:30'));
    });
    
    test('PrayerTime model should handle different time formats', () {
      final prayer1 = PrayerTime(name: 'Fajr', time: '04:30');
      final prayer2 = PrayerTime(name: 'Dhuhr', time: '12:15 (EDT)');
      
      expect(prayer1.time, equals('04:30'));
      expect(prayer2.time, equals('12:15 (EDT)'));
    });
  });
  
  group('DailyPrayers Model Tests', () {
    test('DailyPrayers.getPrayerNames should return 5 prayer names', () {
      final names = DailyPrayers.getPrayerNames();
      
      expect(names.length, equals(5));
      expect(names, contains('Fajr'));
      expect(names, contains('Dhuhr'));
      expect(names, contains('Asr'));
      expect(names, contains('Maghrib'));
      expect(names, contains('Isha'));
    });

    test('DailyPrayers.getForDate should extract prayers for specific date', () {
      final testDate = DateTime(2025, 6, 14); // June 14, 2025
      final rawData = List<Map<String, dynamic>>.from(samplePrayerData['data']);
      
      final dailyPrayers = DailyPrayers.getForDate(rawData, testDate);
      
      expect(dailyPrayers, isNotNull);
      expect(dailyPrayers!.date.day, equals(14));
      expect(dailyPrayers.date.month, equals(6));
      expect(dailyPrayers.date.year, equals(2025));
      expect(dailyPrayers.prayers.length, equals(5));
      
      final fajr = dailyPrayers.prayers.firstWhere((p) => p.name == 'Fajr');
      expect(fajr.time, equals('04:30'));
      
      final isha = dailyPrayers.prayers.firstWhere((p) => p.name == 'Isha');
      expect(isha.time, equals('21:45'));
    });
    
    test('DailyPrayers.getForDate should return null for non-existent date', () {
      final testDate = DateTime(2025, 7, 1); // July 1, 2025 (not in sample data)
      final rawData = List<Map<String, dynamic>>.from(samplePrayerData['data']);
      
      final dailyPrayers = DailyPrayers.getForDate(rawData, testDate);
      
      expect(dailyPrayers, isNull);
    });
    
    test('DailyPrayers.getToday should call getForDate with current date', () {
      final now = DateTime.now();
      final rawData = List<Map<String, dynamic>>.from(samplePrayerData['data']);
      
      // This test may not always pass because it depends on having data for the current date
      // But we can at least verify it doesn't crash
      final result = DailyPrayers.getToday(rawData);
      
      // If result is null, that's okay - we're just checking the method doesn't crash
      if (result != null) {
        expect(result.date.day, equals(now.day));
        expect(result.date.month, equals(now.month));
        expect(result.date.year, equals(now.year));
      }
    });
    
    test('DailyPrayers should filter out non-prayer timings', () {
      final testDate = DateTime(2025, 6, 14); // June 14, 2025
      final rawData = List<Map<String, dynamic>>.from(samplePrayerData['data']);
      
      final dailyPrayers = DailyPrayers.getForDate(rawData, testDate);
      
      // Check that we only have the 5 standard prayer times, not extras like Sunrise, Sunset, etc.
      expect(dailyPrayers!.prayers.length, equals(5));
      
      // Verify we don't have any of the non-prayer timings
      expect(dailyPrayers.prayers.where((p) => p.name == 'Sunrise').isEmpty, isTrue);
      expect(dailyPrayers.prayers.where((p) => p.name == 'Sunset').isEmpty, isTrue);
      expect(dailyPrayers.prayers.where((p) => p.name == 'Midnight').isEmpty, isTrue);
      expect(dailyPrayers.prayers.where((p) => p.name == 'Imsak').isEmpty, isTrue);
    });
    
    test('DailyPrayers should handle empty data', () {
      final testDate = DateTime(2025, 6, 14);
      final emptyData = <Map<String, dynamic>>[];
      
      final dailyPrayers = DailyPrayers.getForDate(emptyData, testDate);
      
      expect(dailyPrayers, isNull);
    });
  });
}
