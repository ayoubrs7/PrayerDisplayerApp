import 'dart:convert';
import 'dart:developer' as developer;
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:prayer_displayer_app/services/annual_prayer_schedule.dart';
import 'package:prayer_displayer_app/services/bluetooth_service.dart';
import 'package:prayer_displayer_app/models/prayer_time.dart';

/// Service for managing prayer timings operations
class PrayerService {
  /// Singleton instance of PrayerService
  static final PrayerService _instance = PrayerService._internal();

  /// Factory constructor to return singleton instance
  factory PrayerService() => _instance;

  /// Private constructor
  PrayerService._internal();

  /// The Bluetooth service instance
  final BleService _bleService = BleService();

  /// List to store prayer timings data
  List<List<int>> prayerTimings = [];

  /// Raw data from API
  List<Map<String, dynamic>> rawPrayerData = [];

  /// Selected date prayers
  DailyPrayers? selectedDayPrayers;

  /// Today's prayers
  DailyPrayers? todayPrayers;

  /// Currently selected date
  DateTime _selectedDate = DateTime.now();

  /// Get the currently selected date
  DateTime get selectedDate => _selectedDate;

  /// Current location
  String? currentCity;
  String? currentCountry;

  /// Cache keys
  static const String _cacheKeyPrayerData = 'prayer_data';
  static const String _cacheKeyCity = 'city';
  static const String _cacheKeyCountry = 'country';
  static const String _cacheKeyMonth = 'month';
  static const String _cacheKeyYear = 'year';

  /// Gets current date and time
  DateTime get currentTime => DateTime.now();

  /// Check and request location permissions
  Future<bool> _checkLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled.');
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permissions are denied.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permissions are permanently denied.');
    }

    return true;
  }

  /// Get current location and fetch prayer times
  Future<void> getPrayerTimings() async {
    try {
      // Ensure location permissions are granted
      await _checkLocationPermission();

      var city = 'Mecca'; // Default city
      var country = 'Saudi Arabia'; // Default country
      bool isDefaultLocation = true;

      // First check if we have cached location
      final cachedLocation = await _getCachedLocation();
      if (cachedLocation != null) {
        city = cachedLocation['city']!;
        country = cachedLocation['country']!;
        currentCity = city;
        currentCountry = country;
        isDefaultLocation = (city == 'Mecca' && country == 'Saudi Arabia');

        // Check if we have cached data for the current month and location
        final cachedData = await _getCachedPrayerData(city, country);
        if (cachedData != null && !isDefaultLocation) {
          rawPrayerData = cachedData;
          todayPrayers = DailyPrayers.getToday(rawPrayerData);
          selectedDayPrayers = todayPrayers;
          _selectedDate = DateTime.now();
          _updatePrayerTimingsFromRawData();
          return;
        }
      }

      // Only get current position if we don't have cached data or if we're using default location
      (city, country) = await _resolveLocation(city, country);
      currentCity = city;
      currentCountry = country;

      // Check again if we have cached data for the updated location
      final cachedData = await _getCachedPrayerData(city, country);
      if (cachedData != null) {
        rawPrayerData = cachedData;
        todayPrayers = DailyPrayers.getToday(rawPrayerData);
        selectedDayPrayers = todayPrayers;
        _selectedDate = DateTime.now();
        _updatePrayerTimingsFromRawData();
        return;
      }

      rawPrayerData = await _fetchPrayerMonth(city, country, currentTime);

      // Cache the data
      await _cachePrayerData(city, country, rawPrayerData);

      // Extract today's prayers
      todayPrayers = DailyPrayers.getToday(rawPrayerData);
      selectedDayPrayers = todayPrayers;
      _selectedDate = DateTime.now();

      // Update prayer timings for BLE
      _updatePrayerTimingsFromRawData();
    } catch (error) {
      developer.log('Error getting prayer times.', error: error);
      rethrow;
    }
  }

  Future<(String, String)> _resolveLocation(String city, String country) async {
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 5));
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      final placemark = placemarks.first;
      return (placemark.locality ?? city, placemark.country ?? country);
    } catch (error) {
      developer.log('Could not resolve location. Using the fallback city.',
          error: error);
      return (city, country);
    }
  }

  Future<List<Map<String, dynamic>>> _fetchPrayerMonth(
    String city,
    String country,
    DateTime month,
  ) async {
    final url = Uri.https(
        'api.aladhan.com', '/v1/calendarByCity/${month.year}/${month.month}', {
      'city': city,
      'country': country,
    });
    final response = await http.get(url).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Failed to get prayer timings: ${response.statusCode}');
    }
    final json = jsonDecode(response.body);
    return List<Map<String, dynamic>>.from(json['data']);
  }

  /// Cache prayer data for current month
  Future<void> _cachePrayerData(
      String city, String country, List<Map<String, dynamic>> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Save the prayer data
      await prefs.setString(_cacheKeyPrayerData, jsonEncode(data));

      // Save the location and month information for validation
      await prefs.setString(_cacheKeyCity, city);
      await prefs.setString(_cacheKeyCountry, country);
      await prefs.setInt(_cacheKeyMonth, currentTime.month);
      await prefs.setInt(_cacheKeyYear, currentTime.year);
    } catch (error) {
      developer.log('Error caching prayer times.', error: error);
    }
  }

  /// Get cached prayer data if it's valid for current month and location
  Future<List<Map<String, dynamic>>?> _getCachedPrayerData(
      String city, String country) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Check if we have cache data
      if (!prefs.containsKey(_cacheKeyPrayerData)) {
        return null;
      }

      // Check if the cache is for the current month
      final cachedMonth = prefs.getInt(_cacheKeyMonth);
      final cachedYear = prefs.getInt(_cacheKeyYear);
      if (cachedMonth != currentTime.month || cachedYear != currentTime.year) {
        return null;
      }

      // Check if the cache is for the same location
      final cachedCity = prefs.getString(_cacheKeyCity);
      final cachedCountry = prefs.getString(_cacheKeyCountry);
      if (cachedCity != city || cachedCountry != country) {
        return null;
      }

      // Get the cached data
      final cachedDataString = prefs.getString(_cacheKeyPrayerData);
      if (cachedDataString == null) {
        return null;
      }

      return List<Map<String, dynamic>>.from(jsonDecode(cachedDataString));
    } catch (error) {
      developer.log('Error reading cached prayer times.', error: error);
      return null;
    }
  }

  /// Get cached location
  Future<Map<String, String>?> _getCachedLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final cachedCity = prefs.getString(_cacheKeyCity);
      final cachedCountry = prefs.getString(_cacheKeyCountry);

      if (cachedCity != null && cachedCountry != null) {
        return {
          'city': cachedCity,
          'country': cachedCountry,
        };
      }

      return null;
    } catch (error) {
      developer.log('Error reading the cached location.', error: error);
      return null;
    }
  }

  /// Clear cached prayer data
  Future<void> clearCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKeyPrayerData);
      await prefs.remove(_cacheKeyCity);
      await prefs.remove(_cacheKeyCountry);
      await prefs.remove(_cacheKeyMonth);
      await prefs.remove(_cacheKeyYear);
    } catch (error) {
      developer.log('Error clearing cached prayer times.', error: error);
    }
  }

  /// Update prayer timings from raw data (used when loading from cache)
  void _updatePrayerTimingsFromRawData() {
    prayerTimings.clear();

    for (var day in rawPrayerData) {
      var timings = day["timings"];
      var date = day["date"]["gregorian"];

      List<int> timingsList = [];

      // Add date marker and date information
      timingsList.add(0x42); // Date marker
      timingsList.add(int.parse(date["day"]));
      timingsList.add(date["month"]["number"]);

      // Split year into two parts (e.g. 20 and 25 for 2025)
      timingsList.add(int.parse(date["year"].substring(0, 2)));
      timingsList.add(int.parse(date["year"].substring(2, 4)));

      // Add prayer times
      for (var key in timings.keys) {
        // Skip non-prayer timings
        if (key == "Sunrise" ||
            key == "Sunset" ||
            key == "Midnight" ||
            key == "Firstthird" ||
            key == "Lastthird" ||
            key == "Imsak") {
          continue;
        }

        var time = timings[key];
        var timeSplit = time.split(":");

        // Add hour
        timingsList.add(int.parse(timeSplit[0]));

        // Add minute
        timeSplit = timeSplit[1].split(" ");
        timingsList.add(int.parse(timeSplit[0]));
      }

      prayerTimings.add(timingsList);
    }
  }

  /// Send the schedule supported by the connected firmware.
  Future<void> sendTimingsToDevice(fbp.BluetoothDevice device) {
    return _bleService.syncSchedule(
      device,
      prepareAnnual: () => _prepareForSync(() async {
        final (city, country) = await _locationForSync();
        return AnnualPrayerSchedule.prepare(
          now: currentTime,
          fetchMonth: (month) => _fetchPrayerMonth(city, country, month),
        );
      }),
      prepareMonthly: () => _prepareForSync(() async {
        await getPrayerTimings();
        if (prayerTimings.isEmpty) {
          throw const FormatException('The monthly schedule is empty.');
        }
        final now = currentTime;
        return [
          [
            0x20,
            now.hour,
            now.minute,
            now.second,
            now.day,
            now.month,
            now.year ~/ 100,
            now.year % 100,
          ],
          [0x69, prayerTimings.length],
          ...prayerTimings,
          [0x88],
        ];
      }),
    );
  }

  Future<(String, String)> _locationForSync() async {
    final city = currentCity;
    final country = currentCountry;
    if (city != null && country != null) return (city, country);

    final cached = await _getCachedLocation();
    if (cached != null) return (cached['city']!, cached['country']!);

    await _checkLocationPermission();
    return _resolveLocation('Mecca', 'Saudi Arabia');
  }

  Future<T> _prepareForSync<T>(Future<T> Function() prepare) async {
    try {
      return await prepare();
    } catch (error) {
      developer.log('Error preparing prayer schedule.', error: error);
      throw const ScheduleSyncException(
          'Could not load a complete prayer schedule. Check your location and internet connection, then try again.');
    }
  }

  /// Set the selected date and update the prayer data
  Future<DailyPrayers?> setSelectedDate(DateTime date) async {
    _selectedDate = date;
    selectedDayPrayers = DailyPrayers.getForDate(rawPrayerData, date);
    return selectedDayPrayers;
  }

  /// Navigate to the next day
  Future<DailyPrayers?> nextDay() async {
    final nextDate = _selectedDate.add(const Duration(days: 1));

    // Check if we're still in the same month
    if (nextDate.month != _selectedDate.month) {
      return null; // Don't go to next month
    }

    return await setSelectedDate(nextDate);
  }

  /// Navigate to the previous day
  Future<DailyPrayers?> previousDay() async {
    final prevDate = _selectedDate.subtract(const Duration(days: 1));

    // Check if we're still in the same month
    if (prevDate.month != _selectedDate.month) {
      return null; // Don't go to previous month
    }

    return await setSelectedDate(prevDate);
  }

  /// Check if there's a next day available (still in the same month)
  bool hasNextDay() {
    final nextDate = _selectedDate.add(const Duration(days: 1));
    return nextDate.month == _selectedDate.month;
  }

  /// Check if there's a previous day available (still in the same month)
  bool hasPreviousDay() {
    final prevDate = _selectedDate.subtract(const Duration(days: 1));
    return prevDate.month == _selectedDate.month;
  }

  /// Go to today
  Future<DailyPrayers?> goToToday() async {
    return await setSelectedDate(DateTime.now());
  }
}
