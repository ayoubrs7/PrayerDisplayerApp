# Prayer Displayer App

Prayer Displayer is a Flutter app for Android and iOS. It shows daily prayer times for your city and sends schedules over Bluetooth Low Energy to a [Prayer Displayer running the companion firmware](https://github.com/ayoubrs7/PrayerDisplayer).

## View prayer times

Open **Prayer Times** and allow location access to look up your city's schedule. Browse any day in the current month. Once downloaded, the current month's schedule is cached on the phone for offline viewing.

The app uses your location to look up a city and country. It sends the city and country to [Aladhan](https://aladhan.com/prayer-times-api) to fetch prayer times.

## Sync a displayer

1. Turn on Bluetooth and power on the displayer.
2. Open **Displayer**, tap **Scan for devices**, and connect to your displayer.
3. Tap **Send prayer times**. Firmware that supports yearly schedules receives up to a year of prayer times. Older firmware receives the current month.

After a power loss, reconnect to restore the clock for a saved yearly schedule. For older firmware, use **Send prayer times** again.

### Screen-off hours

On firmware that supports screen-off scheduling, connect to the displayer and open **Screen-off hours**. Set the off and on times, then tap **Save**. The window repeats daily using your phone's local time, including overnight windows such as 10 PM to 6 AM. Turn off **Repeat every day** and save to disable it. The displayer saves the setting across restarts. Reconnect after a restart to restore its clock.

## Development

See the [Flutter app README](prayer_displayer_app/README.md) for setup, testing, and a guide to the source code.
