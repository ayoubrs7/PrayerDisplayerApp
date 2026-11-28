import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_displayer_app/screens/prayer_times_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('PrayerTimesScreen Widget Tests', () {
    setUp(() {
      // Set up shared preferences for testing
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('Should display loading indicator initially',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PrayerTimesScreen(),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('App should build without errors', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PrayerTimesScreen(),
        ),
      );

      // Simply testing that the widget builds without errors
      expect(find.byType(PrayerTimesScreen), findsOneWidget);
    });
  });
}
