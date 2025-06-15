# Prayer Displayer App

A Flutter application that displays daily prayer times based on location and allows navigation through a monthly prayer schedule.

## Features

- **Location-Based Prayer Times**: Get accurate prayer times for your current location
- **Navigate Monthly Schedule**: Browse through prayer times for any day in the current month
- **Smart Caching**: Prayer times are cached for an entire month for faster loading and offline access
- **Bluetooth Integration**: Connect and send prayer times to compatible Bluetooth devices
- **Optimized Performance**: Minimized location checks and API calls for better battery life

## Getting Started

### Prerequisites

- Flutter 3.0.0 or higher
- Dart 2.17.0 or higher
- Android Studio / VS Code with Flutter extensions
- iOS simulator or physical device (for iOS development)
- Android emulator or physical device (for Android development)

### Installation

1. Clone the repository:
   ```
   git clone https://github.com/yourusername/PrayerDisplayerApp.git
   cd PrayerDisplayerApp/prayer_displayer_app
   ```

2. Install dependencies:
   ```
   flutter pub get
   ```

3. Run the app:
   ```
   flutter run
   ```

## Development

### Project Structure

- `lib/main.dart` - Application entry point
- `lib/models/` - Data models for prayer times
- `lib/screens/` - UI screens and components
- `lib/services/` - API services and business logic
- `lib/proto/` - Protocol buffer definitions for data transfer
- `test/` - Test suites for unit and widget testing

### Key Services

- **PrayerService**: Manages fetching, caching, and navigating prayer times
- **BluetoothService**: Handles Bluetooth connectivity and data transfer

### Testing

Run the tests with:
```
flutter test
```

The test suite includes:
- Model tests (prayer_time.dart models)
- Service tests (PrayerService functionality)
- Widget tests (UI components)

## Dependencies

- **http**: For API requests
- **geolocator**: For location services
- **geocoding**: For converting coordinates to addresses
- **flutter_blue_plus**: For Bluetooth connectivity
- **shared_preferences**: For local caching
- **intl**: For date formatting
