import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;
import 'package:prayer_displayer_app/services/annual_prayer_schedule.dart';

class ScheduleSyncException implements Exception {
  const ScheduleSyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

typedef DisplayOffHours = ({int offMinute, int onMinute});
typedef _DisplayerConnection = ({
  fbp.BluetoothCharacteristic schedule,
  fbp.BluetoothCharacteristic? displayHours,
});

/// Service for handling Bluetooth operations
class BleService {
  /// Singleton instance of BleService
  static final BleService _instance = BleService._internal();

  /// Factory constructor to return singleton instance
  factory BleService() => _instance;

  /// Private constructor
  BleService._internal();

  /// Flag to track scanning status
  bool isScanning = false;

  /// List of discovered PrayerDisplayer devices
  List<fbp.BluetoothDevice> devices = [];

  static final _serviceId = fbp.Guid('4fafc201-1fb5-459e-8fcc-c5c9c331914b');
  static final _characteristicId =
      fbp.Guid('beb5483e-36e1-4688-b7f5-ea07361b26a8');
  static final _displayHoursId =
      fbp.Guid('98cff149-3ba2-4f81-9169-7407b36e5193');
  static const _clockRequired = 0x05;
  final _connections = <fbp.BluetoothDevice, Future<_DisplayerConnection>>{};
  final _syncing = <fbp.BluetoothDevice>{};

  /// Start scanning for PrayerDisplayer devices
  Future<void> startScanning() async {
    isScanning = true;
    devices.clear();

    try {
      await fbp.FlutterBluePlus.startScan(
        withNames: ['PrayerDisplayer'],
        timeout: const Duration(seconds: 4),
      );
      await fbp.FlutterBluePlus.isScanning.firstWhere((scanning) => !scanning);
    } finally {
      isScanning = false;
    }
  }

  /// Stop scanning for Bluetooth devices
  Future<void> stopScan() async {
    if (isScanning) {
      await fbp.FlutterBluePlus.stopScan();
      isScanning = false;
    }
    return Future.value();
  }

  /// Connect and restore the clocks for saved schedules.
  Future<void> connectToDevice(fbp.BluetoothDevice device) async {
    await device.connect();
    try {
      final connection = _displayerConnection(device);
      final (:schedule, :displayHours) = await connection;
      _checkConnection(device, connection);
      final status = schedule.properties.read
          ? _annualStatus(await schedule.read())
          : null;
      _checkConnection(device, connection);
      if (status == _clockRequired) {
        await schedule.write(
          AnnualPrayerSchedule.clockSyncPacket(DateTime.now()),
          withoutResponse: false,
        );
        _checkConnection(device, connection);
        if (_annualStatus(await schedule.read()) != 0x00) {
          throw const ScheduleSyncException(
            'Could not restore the displayer clock. Connect and try again.',
          );
        }
      }
      _checkConnection(device, connection);
      if (displayHours != null &&
          _decodeDisplayHours(await displayHours.read()) != null) {
        _checkConnection(device, connection);
        await _syncDisplayClock(
          displayHours,
          () => _checkConnection(device, connection),
        );
      }
      _checkConnection(device, connection);
    } catch (_) {
      _connections.remove(device);
      if (device.isConnected) await device.disconnect();
      rethrow;
    }
  }

  Future<_DisplayerConnection> _displayerConnection(
    fbp.BluetoothDevice device,
  ) =>
      _connections.putIfAbsent(device, () {
        final discovery = _discoverCharacteristics(device);
        device.connectionState
            .firstWhere(
                (state) => state == fbp.BluetoothConnectionState.disconnected)
            .then((_) {
          if (identical(_connections[device], discovery)) {
            _connections.remove(device);
          }
        });
        return discovery;
      });

  void _checkConnection(
    fbp.BluetoothDevice device,
    Future<_DisplayerConnection> connection,
  ) {
    if (!device.isConnected || !identical(_connections[device], connection)) {
      throw const ScheduleSyncException(
          'The displayer disconnected. Reconnect and try again.');
    }
  }

  Future<_DisplayerConnection> _discoverCharacteristics(
      fbp.BluetoothDevice device) async {
    final services = await device.discoverServices();
    for (final service in services.where((s) => s.serviceUuid == _serviceId)) {
      fbp.BluetoothCharacteristic? schedule;
      fbp.BluetoothCharacteristic? displayHours;
      for (final characteristic in service.characteristics) {
        if (characteristic.characteristicUuid == _characteristicId) {
          schedule = characteristic;
        } else if (characteristic.characteristicUuid == _displayHoursId) {
          displayHours = characteristic;
        }
      }
      if (schedule != null) {
        return (schedule: schedule, displayHours: displayHours);
      }
    }
    throw const ScheduleSyncException(
        'Could not find the prayer schedule service on this displayer.');
  }

  Future<DisplayOffHours?> readDisplayOffHours(fbp.BluetoothDevice device) =>
      _withDisplayHours(
          device,
          (characteristic, _) async =>
              _decodeDisplayHours(await characteristic.read()));

  Future<void> saveDisplayOffHours(
    fbp.BluetoothDevice device,
    DisplayOffHours? hours,
  ) =>
      _withDisplayHours(device, (characteristic, checkConnection) async {
        final off = hours?.offMinute ?? 0;
        final on = hours?.onMinute ?? 0;
        if (hours != null &&
            (off < 0 || off >= 1440 || on < 0 || on >= 1440 || off == on)) {
          throw const ScheduleSyncException(
              'Choose different off and on times.');
        }

        if (hours != null) {
          await _syncDisplayClock(characteristic, checkConnection);
        }
        final packet = ByteData(5)
          ..setUint8(0, 1)
          ..setUint16(1, off, Endian.little)
          ..setUint16(3, on, Endian.little);
        await characteristic.write(packet.buffer.asUint8List());
        checkConnection();
        final response = await characteristic.read();
        if (_displayHoursResponse(response).getUint8(0) != 0 ||
            _decodeDisplayHours(response) != hours) {
          throw const ScheduleSyncException(
            'The displayer could not save the screen-off schedule. Try again.',
          );
        }
      });

  Future<T> _withDisplayHours<T>(
    fbp.BluetoothDevice device,
    Future<T> Function(fbp.BluetoothCharacteristic, void Function()) action,
  ) async {
    final connection = _displayerConnection(device);
    final characteristic = (await connection).displayHours;
    void checkConnection() => _checkConnection(device, connection);
    checkConnection();
    if (characteristic == null) {
      throw const ScheduleSyncException(
        'Update this displayer’s firmware to set screen-off hours.',
      );
    }
    final result = await action(characteristic, checkConnection);
    checkConnection();
    return result;
  }

  static Future<void> _syncDisplayClock(
    fbp.BluetoothCharacteristic characteristic,
    void Function() checkConnection,
  ) async {
    await characteristic.write(_displayClockPacket(DateTime.now()));
    checkConnection();
    final response = await characteristic.read();
    checkConnection();
    if (_displayHoursResponse(response).getUint8(0) != 0) {
      throw const ScheduleSyncException('Could not sync the display clock.');
    }
  }

  static ByteData _displayHoursResponse(List<int> value) {
    if (value.length != 5) {
      throw const ScheduleSyncException(
          'Could not read the screen-off schedule.');
    }
    return ByteData.sublistView(Uint8List.fromList(value));
  }

  static DisplayOffHours? _decodeDisplayHours(List<int> value) {
    final response = _displayHoursResponse(value);
    final off = response.getUint16(1, Endian.little);
    final on = response.getUint16(3, Endian.little);
    if (off == 0 && on == 0) return null;
    if (off >= 1440 || on >= 1440 || off == on) {
      throw const ScheduleSyncException(
          'Could not read the screen-off schedule.');
    }
    return (offMinute: off, onMinute: on);
  }

  static List<int> _displayClockPacket(DateTime now) {
    final seconds = now.millisecondsSinceEpoch ~/ 1000;
    int offsetAt(int epoch) => DateTime.fromMillisecondsSinceEpoch(epoch * 1000)
        .timeZoneOffset
        .inMinutes;

    var offset = offsetAt(seconds);
    final packet = ByteData(19)
      ..setUint8(0, 2)
      ..setUint32(1, seconds, Endian.little)
      ..setInt16(5, offset, Endian.little);

    // Two upcoming changes cover a full daylight-saving cycle in most zones.
    var last = seconds;
    var field = 7;
    for (var day = 1; day <= 370 && field < 19; day++) {
      final sample = seconds + day * 86400;
      final nextOffset = offsetAt(sample);
      if (nextOffset != offset) {
        var low = last;
        var high = sample;
        while (high - low > 1) {
          final middle = (low + high) ~/ 2;
          if (offsetAt(middle) == offset) {
            low = middle;
          } else {
            high = middle;
          }
        }
        packet
          ..setUint32(field, high, Endian.little)
          ..setInt16(field + 4, nextOffset, Endian.little);
        field += 6;
        offset = nextOffset;
      }
      last = sample;
    }
    return packet.buffer.asUint8List();
  }

  /// Detect the protocol and send a complete schedule on the same connection.
  Future<void> syncSchedule(
    fbp.BluetoothDevice device, {
    required Future<AnnualPrayerSchedule> Function() prepareAnnual,
    required Future<List<List<int>>> Function() prepareMonthly,
  }) async {
    if (!_syncing.add(device)) {
      throw const ScheduleSyncException('This displayer is already syncing.');
    }
    try {
      if (!device.isConnected) {
        throw const ScheduleSyncException(
            'Reconnect the displayer and try again.');
      }
      final connection = _displayerConnection(device);
      final fbp.BluetoothCharacteristic characteristic;
      try {
        characteristic = (await connection).schedule;
      } catch (_) {
        if (identical(_connections[device], connection)) {
          _connections.remove(device);
        }
        rethrow;
      }

      void checkConnection() => _checkConnection(device, connection);

      Future<void> write(List<int> packet) {
        checkConnection();
        return characteristic.write(packet, withoutResponse: false);
      }

      checkConnection();
      final capability = characteristic.properties.read
          ? await characteristic.read()
          : const <int>[];
      if (_annualStatus(capability) == null) {
        for (final packet in await prepareMonthly()) {
          await write(packet);
        }
        return;
      }

      final schedule = await prepareAnnual();
      await write(schedule.beginPacket);
      for (final packet in schedule.dayPackets) {
        await write(packet);
      }
      await write(AnnualPrayerSchedule.commitPacket(DateTime.now()));
      checkConnection();
      final status = _annualStatus(await characteristic.read());
      checkConnection();
      if (status != 0x02) {
        throw ScheduleSyncException(switch (status) {
          0x03 => 'The displayer rejected the prayer schedule. Try again.',
          0x04 => 'The displayer could not save the prayer schedule to flash.',
          _ =>
            'The displayer did not confirm that it saved the prayer schedule.',
        });
      }
    } finally {
      _syncing.remove(device);
    }
  }

  static int? _annualStatus(List<int> value) => value.length == 4 &&
          value[0] == 0x50 &&
          value[1] == 0x44 &&
          value[2] == 0x01
      ? value[3]
      : null;

  /// Dispose of resources
  void dispose() {
    stopScan();
  }
}
