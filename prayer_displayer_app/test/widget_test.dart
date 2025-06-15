// This is a comprehensive test suite for the Prayer Displayer app.
//
// Tests cover models, services, and UI components to ensure the app functions correctly.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';
import 'package:prayer_displayer_app/main.dart';
import 'package:prayer_displayer_app/models/prayer_time.dart';
import 'package:prayer_displayer_app/services/prayer_service.dart';
import 'package:prayer_displayer_app/screens/prayer_times_screen.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

// Generate mocks for external dependencies
@GenerateMocks([http.Client])
import 'widget_test.mocks.dart';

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
  TestWidgetsFlutterBinding.ensureInitialized();
  
  group('Model Tests', () {
    test('PrayerTime model should store name and time correctly', () {
      final prayer = PrayerTime(name: 'Fajr', time: '04:30');
      
      expect(prayer.name, equals('Fajr'));
      expect(prayer.time, equals('04:30'));
    });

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
  });

  group('Date Navigation Tests', () {
    test('hasNextDay should return true when not at month end', () {
      final service = PrayerService();
      // Mock internal state - June 14, 2025
      service.setSelectedDate(DateTime(2025, 6, 14));
      
      expect(service.hasNextDay(), isTrue);
    });
    
    test('hasNextDay should return false at month end', () {
      final service = PrayerService();
      // Set to last day of month - June 30, 2025
      service.setSelectedDate(DateTime(2025, 6, 30));
      
      expect(service.hasNextDay(), isFalse);
    });
    
    test('hasPreviousDay should return true when not at month start', () {
      final service = PrayerService();
      // Mock internal state - June 14, 2025
      service.setSelectedDate(DateTime(2025, 6, 14));
      
      expect(service.hasPreviousDay(), isTrue);
    });
    
    test('hasPreviousDay should return false at month start', () {
      final service = PrayerService();
      // Set to first day of month - June 1, 2025
      service.setSelectedDate(DateTime(2025, 6, 1));
      
      expect(service.hasPreviousDay(), isFalse);
    });
    
    test('nextDay should increment day within same month', () async {
      final service = PrayerService();
      
      // Initialize with sample data
      service.rawPrayerData = List<Map<String, dynamic>>.from(samplePrayerData['data']);
      service.setSelectedDate(DateTime(2025, 6, 14));
      
      // Navigate to next day
      final nextDay = await service.nextDay();
      
      expect(nextDay, isNotNull);
      expect(service.selectedDate.day, equals(15));
      expect(service.selectedDate.month, equals(6));
      expect(service.selectedDate.year, equals(2025));
    });
    
    test('previousDay should decrement day within same month', () async {
      final service = PrayerService();
      
      // Initialize with sample data
      service.rawPrayerData = List<Map<String, dynamic>>.from(samplePrayerData['data']);
      service.setSelectedDate(DateTime(2025, 6, 15));
      
      // Navigate to previous day
      final prevDay = await service.previousDay();
      
      expect(prevDay, isNotNull);
      expect(service.selectedDate.day, equals(14));
      expect(service.selectedDate.month, equals(6));
      expect(service.selectedDate.year, equals(2025));
    });
    
    test('goToToday should reset to current date', () async {
      final service = PrayerService();
      
      // Initialize with sample data
      service.rawPrayerData = List<Map<String, dynamic>>.from(samplePrayerData['data']);
      
      // Set to a different date
      service.setSelectedDate(DateTime(2025, 6, 30));
      
      // Go back to today
      final today = DateTime.now();
      final result = await service.goToToday();
      
      expect(service.selectedDate.day, equals(today.day));
      expect(service.selectedDate.month, equals(today.month));
      expect(service.selectedDate.year, equals(today.year));
    });
  });

  group('UI Widget Tests', () {
    testWidgets('App loads correctly', (WidgetTester tester) async {
      // Build our app and trigger a frame.
      await tester.pumpWidget(PrayerDisplayerApp());

      // Verify that an AppBar is present
      expect(find.byType(AppBar), findsOneWidget);
      
      // Verify app title is present in the AppBar
      expect(find.text('Prayer Displayer'), findsOneWidget);
    });
    
    testWidgets('PrayerTimesScreen should display loading indicator initially', (WidgetTester tester) async {
      // Build the PrayerTimesScreen widget
      await tester.pumpWidget(
        MaterialApp(
          home: PrayerTimesScreen(),
        ),
      );
      
      // Initially, the screen should show a loading indicator
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });
}
