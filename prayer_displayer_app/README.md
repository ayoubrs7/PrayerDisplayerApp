# Prayer Displayer Flutter app

See the [repository README](../README.md) for features and instructions for connecting a displayer.

## Setup

- Install [Flutter](https://docs.flutter.dev/install). The project uses Flutter 3.19.6 and Dart 3.3.4.
- For Android, install Android SDK Platform 35, NDK 26.1.10909125, and JDK 17 for the [Android Gradle Plugin](https://developer.android.com/build/releases/agp-8-6-0-release-notes).
- For iOS, set up Xcode and CocoaPods on macOS.
- Use a physical Android or iOS device and a compatible displayer to test Bluetooth sync.

From the repository root, run:

```sh
cd prayer_displayer_app
flutter doctor
flutter pub get
flutter run
```

## Source code

- `lib/main.dart` starts the app and defines its theme.
- `lib/screens/` contains the prayer schedule and Bluetooth screens.
- `lib/models/` contains the daily prayer data models.
- `lib/services/prayer_service.dart` resolves location and fetches and caches prayer times.
- `lib/services/annual_prayer_schedule.dart` prepares the yearly schedule for compatible firmware.
- `lib/services/bluetooth_service.dart` handles discovery, sync, and screen-off hours.
- `test/` covers models, services, widgets, and schedule sync.

## Check changes

Run these commands from this directory:

```sh
flutter analyze
flutter test
```
