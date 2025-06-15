import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prayer_displayer_app/screens/navigation_container.dart';

/// Entry point for the application
void main() {
  // Set preferred orientations
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  
  runApp(PrayerDisplayerApp());
}

/// Main application widget
class PrayerDisplayerApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Prayer Displayer',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: _getPlatformSpecificHome(),
      debugShowCheckedModeBanner: false,
    );
  }
  
  /// Returns platform-specific home screen
  Widget _getPlatformSpecificHome() {
    // Check if running on Android or iOS
    if (Platform.isAndroid || Platform.isIOS) {
      return NavigationContainer();
    } else {
      // Show unsupported platform message for desktop and web
      return Scaffold(
        appBar: AppBar(
          title: Text('Prayer Displayer'),
          centerTitle: true,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.bluetooth_disabled,
                size: 80,
                color: Colors.grey,
              ),
              SizedBox(height: 20),
              Text(
                'Bluetooth functionality is only available on mobile devices.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18),
              ),
              SizedBox(height: 10),
              Text(
                'Please run this app on an Android or iOS device.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Colors.grey[700]),
              ),
            ],
          ),
        ),
      );
    }
  }
}
