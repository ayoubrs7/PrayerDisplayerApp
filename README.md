# Prayer Displayer App

A cross-platform mobile application built with Flutter that displays accurate prayer times based on the user's location. The app provides daily prayer times and allows users to browse through prayer schedules for the current month.

## Features

- **Location-Based Prayer Times**: Automatically fetches prayer times based on the user's current location
- **Monthly Prayer Schedule**: Allows users to navigate through the entire month's prayer schedule
- **Data Caching**: Stores prayer times locally for faster loading and offline access
- **Bluetooth Connectivity**: Sends prayer times to compatible Bluetooth devices
- **Optimized Location Services**: Minimizes battery usage by intelligently checking location only when needed
- **Cross-Platform**: Works on iOS, Android, and desktop platforms

## Technical Details

- Built with Flutter for cross-platform compatibility
- Uses the Aladhan Prayer Times API for accurate prayer calculations
- Implements caching with SharedPreferences for improved performance
- Employs Geolocator and Geocoding for location services
- Features Flutter Blue Plus for Bluetooth connectivity
- Includes comprehensive test coverage with Flutter Test

## Project Structure

- `lib/models/`: Data models for prayer times
- `lib/screens/`: UI screens and widgets
- `lib/services/`: Business logic and API services
- `test/`: Test suites for models, services, and UI

## Getting Started

See the [prayer_displayer_app/README.md](prayer_displayer_app/README.md) for detailed installation and development instructions.