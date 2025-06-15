import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;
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
  
  /// Today's prayers
  DailyPrayers? todayPrayers;
  
  /// Current location
  String? currentCity;
  String? currentCountry;
  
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
        print("Using default location: $city, $country");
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
        
        // Extract today's prayers
        todayPrayers = DailyPrayers.getToday(rawPrayerData);
        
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
}
