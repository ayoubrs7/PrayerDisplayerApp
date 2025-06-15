import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;
import 'package:shared_preferences/shared_preferences.dart';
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
        if (cachedData != null && !isDefaultLocation) {          print("Using cached prayer data for $city, $country");
          rawPrayerData = cachedData;
          todayPrayers = DailyPrayers.getToday(rawPrayerData);
          selectedDayPrayers = todayPrayers;
          _selectedDate = DateTime.now();
          _updatePrayerTimingsFromRawData();
          return;
        }
      }
      
      // Only get current position if we don't have cached data or if we're using default location
      try {
        var position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high
        ).timeout(Duration(seconds: 5));
        
        List<Placemark> placemarks = await placemarkFromCoordinates(
          position.latitude, 
          position.longitude
        );
        
        print("Placemark: ${placemarks[0].toJson()}");
        country = placemarks[0].country ?? country;
        city = placemarks[0].locality ?? city;
        
        // Store the current location
        currentCity = city;
        currentCountry = country;
      } catch (e) {
        print("Failed to get placemark: $e");
        print("Using location: $city, $country");
      }

      // Check again if we have cached data for the updated location
      final cachedData = await _getCachedPrayerData(city, country);
      if (cachedData != null) {        print("Using cached prayer data");
        rawPrayerData = cachedData;
        todayPrayers = DailyPrayers.getToday(rawPrayerData);
        selectedDayPrayers = todayPrayers;
        _selectedDate = DateTime.now();
        _updatePrayerTimingsFromRawData();
        return;
      }

      // Construct API URL
      final url = "http://api.aladhan.com/v1/calendarByCity/" +
          "${currentTime.year}/${currentTime.month}" +
          "?city=$city&country=$country";
      
      // Fetch prayer timings from API
      final response = await http.get(Uri.parse(url));
      
      if (response.statusCode == 200) {
        var responseJson = jsonDecode(response.body);
          // Store raw data
        rawPrayerData = List<Map<String, dynamic>>.from(responseJson['data']);
        
        // Cache the data
        await _cachePrayerData(city, country, rawPrayerData);
        
        // Extract today's prayers
        todayPrayers = DailyPrayers.getToday(rawPrayerData);
        selectedDayPrayers = todayPrayers;
        _selectedDate = DateTime.now();
        
        // Update prayer timings for BLE
        _updatePrayerTimings(response.body);
      } else {
        throw Exception("Failed to get prayer timings: ${response.statusCode}");
      }
    } catch (e) {
      print("Error getting prayer timings: $e");
      rethrow;
    }
  }

  /// Cache prayer data for current month
  Future<void> _cachePrayerData(String city, String country, List<Map<String, dynamic>> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Save the prayer data
      await prefs.setString(_cacheKeyPrayerData, jsonEncode(data));
      
      // Save the location and month information for validation
      await prefs.setString(_cacheKeyCity, city);
      await prefs.setString(_cacheKeyCountry, country);
      await prefs.setInt(_cacheKeyMonth, currentTime.month);
      await prefs.setInt(_cacheKeyYear, currentTime.year);
      
      print("Prayer data cached successfully");
    } catch (e) {
      print("Error caching prayer data: $e");
    }
  }

  /// Get cached prayer data if it's valid for current month and location
  Future<List<Map<String, dynamic>>?> _getCachedPrayerData(String city, String country) async {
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
        print("Cache is for a different month");
        return null;
      }
      
      // Check if the cache is for the same location
      final cachedCity = prefs.getString(_cacheKeyCity);
      final cachedCountry = prefs.getString(_cacheKeyCountry);
      if (cachedCity != city || cachedCountry != country) {
        print("Cache is for a different location");
        return null;
      }
      
      // Get the cached data
      final cachedDataString = prefs.getString(_cacheKeyPrayerData);
      if (cachedDataString == null) {
        return null;
      }
      
      return List<Map<String, dynamic>>.from(jsonDecode(cachedDataString));
    } catch (e) {
      print("Error retrieving cached prayer data: $e");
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
    } catch (e) {
      print("Error retrieving cached location: $e");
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
      print("Prayer data cache cleared");
    } catch (e) {
      print("Error clearing prayer data cache: $e");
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

  /// Parse the API response and update prayer timings
  void _updatePrayerTimings(String responseBody) {
    prayerTimings.clear();
    var result = jsonDecode(responseBody);
    var data = result["data"];
    
    for (var day in data) {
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

  /// Send current time and prayer timings to a device
  Future<void> sendTimingsToDevice(fbp.BluetoothDevice device) async {
    try {
      var now = DateTime.now();
      
      // Send current time data
      await _bleService.sendData(device, [
        0x20, // Time marker
        now.hour,
        now.minute,
        now.second,
        now.day,
        now.month,
        int.parse(now.year.toString().substring(0, 2)),
        int.parse(now.year.toString().substring(2, 4))
      ]);

      // Send number of days
      int numDays = prayerTimings.length;
      await _bleService.sendData(device, [0x69, numDays]); // Number of days marker and count

      // Send each day's prayer timings
      for (var timing in prayerTimings) {
        await _bleService.sendData(device, timing);
      }
      
      // Send end marker
      await _bleService.sendData(device, [0x88]); // End marker
    } catch (e) {
      print("Error sending timings to device: $e");
      rethrow;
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
    final nextDate = _selectedDate.add(Duration(days: 1));
    
    // Check if we're still in the same month
    if (nextDate.month != _selectedDate.month) {
      return null; // Don't go to next month
    }
    
    return await setSelectedDate(nextDate);
  }
  
  /// Navigate to the previous day
  Future<DailyPrayers?> previousDay() async {
    final prevDate = _selectedDate.subtract(Duration(days: 1));
    
    // Check if we're still in the same month
    if (prevDate.month != _selectedDate.month) {
      return null; // Don't go to previous month
    }
    
    return await setSelectedDate(prevDate);
  }
  
  /// Check if there's a next day available (still in the same month)
  bool hasNextDay() {
    final nextDate = _selectedDate.add(Duration(days: 1));
    return nextDate.month == _selectedDate.month;
  }
  
  /// Check if there's a previous day available (still in the same month)
  bool hasPreviousDay() {
    final prevDate = _selectedDate.subtract(Duration(days: 1));
    return prevDate.month == _selectedDate.month;
  }
  
  /// Go to today
  Future<DailyPrayers?> goToToday() async {
    return await setSelectedDate(DateTime.now());
  }
}
