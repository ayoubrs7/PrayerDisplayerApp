import 'dart:async';
import 'dart:convert';

import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prayer_displayer_app/services/annual_prayer_schedule.dart';
import 'package:prayer_displayer_app/services/bluetooth_service.dart';
import 'package:prayer_displayer_app/services/prayer_service.dart';

void main() {
  test('reads and saves screen-off hours on the settings characteristic',
      () async {
    final settings = _displayHours([
      [0, 0, 0, 0, 0],
      [0, 0, 0, 0, 0],
      [0, 0x28, 0x05, 0x68, 0x01],
      [0, 0, 0, 0, 0],
    ]);
    final device = _device([], settings: settings);
    final service = BleService();
    expect(await service.readDisplayOffHours(device), isNull);
    await service.saveDisplayOffHours(device, (offMinute: 1320, onMinute: 360));
    expect(settings.writes.first, hasLength(19));
    expect(settings.writes.first[0], 2);
    expect(settings.writes[1], [1, 0x28, 0x05, 0x68, 0x01]);
    await service.saveDisplayOffHours(device, null);
    expect(settings.writes.last, [1, 0, 0, 0, 0]);
    expect(device.characteristic.writes, isEmpty);
  });

  test('refreshes the screen clock when reconnecting to saved hours', () async {
    final settings = _displayHours([
      [0, 0x28, 0x05, 0x68, 0x01],
      [0, 0x28, 0x05, 0x68, 0x01],
    ]);
    final device = _device([_status(0x00)], settings: settings);
    await BleService().connectToDevice(device);
    expect(settings.writes.single.first, 2);
    expect(device.characteristic.writes, isEmpty);
  });

  test('reports older firmware and failed flash saves', () async {
    const hours = (offMinute: 1320, onMinute: 360);
    final oldDevice = _device([]);
    await expectLater(
      BleService().readDisplayOffHours(oldDevice),
      throwsA(isA<ScheduleSyncException>()),
    );
    expect(oldDevice.characteristic.writes, isEmpty);
    oldDevice.states.add(fbp.BluetoothConnectionState.disconnected);
    await Future<void>.delayed(Duration.zero);

    final settings = _displayHours([
      [0, 0, 0, 0, 0],
      [2, 0, 0, 0, 0],
    ]);
    final device = _device([], settings: settings);
    await expectLater(
      BleService().saveDisplayOffHours(device, hours),
      throwsA(isA<ScheduleSyncException>()),
    );
  });

  test('encodes local dates across months, years and leap day', () async {
    final months = <DateTime>[];
    final schedule = await AnnualPrayerSchedule.prepare(
      // Toronto is still on December 31.
      now: DateTime.utc(2024, 1, 1, 2),
      fetchMonth: (month) async {
        months.add(month);
        return _monthRows(month);
      },
    );
    final first = DateTime.utc(2023, 12, 31);
    final firstDay = first.difference(DateTime.utc(1970)).inDays;
    expect(schedule.beginPacket,
        [0x70, 0x6e, 0x01, firstDay & 255, firstDay >> 8]);
    expect(months.toSet(), {
      for (var i = 0; i <= 12; i++) DateTime.utc(2023, 12 + i),
    });
    expect(months, hasLength(13));
    expect(schedule.dayPackets, hasLength(366));
    for (var i = 0; i < 366; i++) {
      expect(schedule.dayPackets[i], hasLength(18));
      expect(schedule.dayPackets[i].take(3), [0x71, i & 255, i >> 8]);
    }
    final leapIndex = DateTime.utc(2024, 2, 29).difference(first).inDays;
    expect(_minute(schedule.dayPackets[leapIndex], 0), 5 * 60 + 29);
    expect(_minute(schedule.dayPackets[leapIndex + 1], 0), 5 * 60 + 1);
    expect(_minute(schedule.dayPackets.last, 0), 5 * 60 + 30);
    expect(schedule.dayPackets.first.sublist(3, 6), [0x4b, 0xa1, 0x16]);
    expect(
      AnnualPrayerSchedule.commitPacket(
          DateTime.fromMillisecondsSinceEpoch(0x12345678 * 1000)),
      [0x72, 0x78, 0x56, 0x34, 0x12],
    );
  });

  test('uses February 28 as the anniversary of a February 29 start', () async {
    final schedule = await _prepare(DateTime.utc(2024, 2, 29, 12));
    expect(schedule.dayPackets, hasLength(365));
    expect(_minute(schedule.dayPackets.first, 0), 5 * 60 + 29);
    expect(_minute(schedule.dayPackets.last, 0), 5 * 60 + 27);
  });

  test('resolves offsets at each prayer on spring and fall change dates',
      () async {
    final schedule = await _prepare(DateTime.utc(2024, 3, 9, 12));
    final spring = schedule.dayPackets[1];
    // In this fixture Fajr is before the spring transition and Dhuhr is after.
    expect(_offset(spring, 0), -300);
    expect(_offset(spring, 1), -240);
    final fall =
        DateTime.utc(2024, 11, 3).difference(DateTime.utc(2024, 3, 9)).inDays;
    expect(_offset(schedule.dayPackets[fall - 1], 0), -240);
    expect(_offset(schedule.dayPackets[fall], 0), -240);
    expect(_offset(schedule.dayPackets[fall], 1), -300);
    expect(_minute(schedule.dayPackets[fall], 0), 90);
    expect(_minute(schedule.dayPackets[fall], 1), 90);
    expect(schedule.dayPackets[0].sublist(6, 9), [0x4a, 0xa1, 0x16]);
  });

  test('rejects missing, duplicate, and malformed data in future months',
      () async {
    for (final corrupt in <void Function(List<Map<String, dynamic>>)>[
      (rows) => rows.removeAt(14),
      (rows) => rows.add(rows[14]),
      (rows) => rows[14]['timings']['Isha'] = '24:01',
      (rows) => rows[14]['meta']['timezone'] = 'Europe/Paris',
    ]) {
      await expectLater(
        AnnualPrayerSchedule.prepare(
          now: DateTime.utc(2024, 1, 10, 12),
          fetchMonth: (month) async {
            final rows = _monthRows(month);
            if (month == DateTime.utc(2024, 6)) corrupt(rows);
            return rows;
          },
        ),
        throwsFormatException,
      );
    }
  });

  test('connecting restores the clock with one write and confirms recovery',
      () async {
    final device = _device([_status(0x05), _status(0x00)]);
    final before = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await BleService().connectToDevice(device);
    final after = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    final packet = device.characteristic.writes.single;
    expect(packet, hasLength(5));
    expect(packet.first, 0x73);
    final seconds =
        packet[1] | packet[2] << 8 | packet[3] << 16 | packet[4] << 24;
    expect(seconds, inInclusiveRange(before, after));
    expect(device.characteristic.readCount, 2);
  });

  test('connecting writes nothing if the displayer has no clock request',
      () async {
    for (final response in [
      _status(0x00),
      [0x88]
    ]) {
      final device = _device([response]);
      await BleService().connectToDevice(device);
      expect(device.characteristic.writes, isEmpty);
      device.states.add(fbp.BluetoothConnectionState.disconnected);
      await Future<void>.delayed(Duration.zero);
    }
  });

  test('an unconfirmed clock restore disconnects so the user can retry',
      () async {
    final device = _device([_status(0x05), _status(0x05)]);
    await expectLater(
      BleService().connectToDevice(device),
      throwsA(isA<ScheduleSyncException>()),
    );
    expect(device.disconnectCount, 1);
  });

  test('uses only the monthly packets on older readable firmware', () async {
    final device = _device([
      [0x88]
    ]);
    final monthly = [
      [0x20, 8, 0, 0, 1, 1, 20, 24],
      [0x69, 1],
      [0x42, 1, 1, 20, 24, 5, 30, 12, 1, 15, 2, 18, 3, 20, 4],
      [0x88],
    ];
    await BleService().syncSchedule(
      device,
      prepareAnnual: () async => throw StateError('Unexpected annual fetch'),
      prepareMonthly: () async => monthly,
    );
    expect(device.characteristic.writes, monthly);
    expect(device.characteristic.readCount, 1);
    expect(device.discoveryCount, 1);
  });

  test('failed preparation writes nothing and still surfaces the error',
      () async {
    final device = _device([_status(0x00)]);
    await expectLater(
      BleService().syncSchedule(
        device,
        prepareAnnual: () async => throw const FormatException('Bad calendar'),
        prepareMonthly: _unexpectedMonthly,
      ),
      throwsFormatException,
    );
    expect(device.characteristic.writes, isEmpty);
  });

  test('sync fetches the entire range using the selected city and defaults',
      () async {
    final service = PrayerService();
    service.currentCity = 'Québec City';
    service.currentCountry = 'Canada';
    addTearDown(() {
      service.currentCity = null;
      service.currentCountry = null;
    });
    final device = _device([_status(0x00), _status(0x02)]);
    final fetched = <DateTime>{};
    await http.runWithClient(
      () => service.sendTimingsToDevice(device),
      () => MockClient((request) async {
        expect(request.url.scheme, 'https');
        expect(request.url.queryParameters, {
          'city': 'Québec City',
          'country': 'Canada',
        });
        expect(device.characteristic.writes, isEmpty);
        final [version, endpoint, year, month] = request.url.pathSegments;
        expect([version, endpoint], ['v1', 'calendarByCity']);
        final date = DateTime.utc(int.parse(year), int.parse(month));
        expect(fetched.add(date), isTrue);
        return http.Response(jsonEncode({'data': _monthRows(date)}), 200);
      }),
    );
    expect(fetched.length, inInclusiveRange(12, 14));
    expect(device.characteristic.writes.first.first, 0x70);
    expect(device.characteristic.writes.last.first, 0x72);
  });

  test('a reconnect during preparation invalidates the old characteristic',
      () async {
    final device = _device([_status(0x00), _status(0x00), _status(0x02)]);
    final schedule = await _prepare(DateTime.utc(2024, 1, 1, 12));
    final preparationStarted = Completer<void>();
    final pendingSchedule = Completer<AnnualPrayerSchedule>();
    final interrupted = BleService().syncSchedule(
      device,
      prepareAnnual: () {
        preparationStarted.complete();
        return pendingSchedule.future;
      },
      prepareMonthly: _unexpectedMonthly,
    );
    final failure =
        expectLater(interrupted, throwsA(isA<ScheduleSyncException>()));
    await preparationStarted.future;
    device.states.add(fbp.BluetoothConnectionState.disconnected);
    device.states.add(fbp.BluetoothConnectionState.connected);
    await Future<void>.delayed(Duration.zero);
    pendingSchedule.complete(schedule);
    await failure;
    expect(device.characteristic.writes, isEmpty);

    await BleService().syncSchedule(
      device,
      prepareAnnual: () async => schedule,
      prepareMonthly: _unexpectedMonthly,
    );
    expect(device.discoveryCount, 2);
    expect(device.characteristic.writes[1], schedule.dayPackets.first);
  });

  test('restarts an interrupted transfer at zero and waits for saved status',
      () async {
    final device = _device([_status(0x00), _status(0x01), _status(0x02)]);
    final schedule = await _prepare(DateTime.utc(2024, 1, 1, 12));
    final characteristic = device.characteristic..failWriteAt = 2;
    Future<void> sync() => BleService().syncSchedule(
          device,
          prepareAnnual: () async => schedule,
          prepareMonthly: _unexpectedMonthly,
        );

    await expectLater(sync(), throwsStateError);
    expect(
        characteristic.writes, [schedule.beginPacket, schedule.dayPackets[0]]);
    expect(characteristic.readCount, 1);

    characteristic.writes.clear();
    characteristic.failWriteAt = null;
    characteristic.onCommit = Completer<void>();
    final saved = characteristic.saved = Completer<List<int>>();
    var completed = false;
    final retry = sync().then((_) => completed = true);
    await characteristic.onCommit!.future;
    expect(completed, isFalse);
    expect(characteristic.writes.take(schedule.dayPackets.length + 1),
        [schedule.beginPacket, ...schedule.dayPackets]);
    expect(characteristic.writes.last.first, 0x72);
    expect(device.discoveryCount, 1);
    saved.complete(_status(0x02));
    await retry;
    expect(characteristic.readCount, 3);
  });

  test('reports firmware rejection even after all writes succeed', () async {
    final device = _device([_status(0x00), _status(0x04)]);
    await expectLater(
      BleService().syncSchedule(
        device,
        prepareAnnual: () => _prepare(DateTime.utc(2024, 1, 1, 12)),
        prepareMonthly: _unexpectedMonthly,
      ),
      throwsA(isA<ScheduleSyncException>()),
    );
    expect(device.characteristic.writes.last.first, 0x72);
  });
}

Future<AnnualPrayerSchedule> _prepare(DateTime time) =>
    AnnualPrayerSchedule.prepare(
      now: time,
      fetchMonth: (month) async => _monthRows(month),
    );

List<Map<String, dynamic>> _monthRows(DateTime month) => [
      for (var day = 1;
          day <= DateTime.utc(month.year, month.month + 1, 0).day;
          day++)
        {
          'date': {
            'gregorian': {
              'date':
                  '${_twoDigits(day)}-${_twoDigits(month.month)}-${month.year}',
            },
          },
          'meta': {'timezone': 'America/Toronto'},
          'timings': {
            // Reverse the API order to exercise the protocol's fixed field order.
            'Isha': '20:00',
            'Maghrib': '18:00',
            'Asr': '15:00',
            'Dhuhr': month.month == 11 && day == 3 ? '01:30 (EST)' : '05:30',
            'Fajr': month.month == 11 && day == 3
                ? '01:30 (EDT)'
                : month.month == 3 && day == 10
                    ? '01:30 (EST)'
                    : '05:${_twoDigits(day)} (ET)',
          },
        },
    ];

String _twoDigits(int n) => n.toString().padLeft(2, '0');
int _packedPrayer(List<int> packet, int prayer) {
  final start = 3 + prayer * 3;
  return packet[start] | packet[start + 1] << 8 | packet[start + 2] << 16;
}

int _minute(List<int> packet, int prayer) =>
    _packedPrayer(packet, prayer) & 0x7ff;
int _offset(List<int> packet, int prayer) =>
    (_packedPrayer(packet, prayer) >> 11) - 1024;

List<int> _status(int value) => [0x50, 0x44, 0x01, value];
Future<List<List<int>>> _unexpectedMonthly() async =>
    throw StateError('Unexpected monthly fetch');

_FakeCharacteristic _displayHours(List<List<int>> reads) =>
    _FakeCharacteristic(reads, uuid: '98cff149-3ba2-4f81-9169-7407b36e5193');

_FakeDevice _device(List<List<int>> reads, {_FakeCharacteristic? settings}) {
  final device = _FakeDevice(_FakeCharacteristic(reads), settings);
  addTearDown(() async {
    device.states.add(fbp.BluetoothConnectionState.disconnected);
    await device.states.close();
  });
  return device;
}

class _FakeDevice extends fbp.BluetoothDevice {
  _FakeDevice(this.characteristic, this.settings)
      : super.fromId('00:00:00:00:00:01');

  final _FakeCharacteristic characteristic;
  final _FakeCharacteristic? settings;
  final states = StreamController<fbp.BluetoothConnectionState>.broadcast();
  int discoveryCount = 0;
  int disconnectCount = 0;

  @override
  Future<void> connect({
    Duration timeout = const Duration(seconds: 35),
    int? mtu = 512,
    bool autoConnect = false,
  }) async {}

  @override
  Future<void> disconnect({
    int timeout = 35,
    bool queue = true,
    int androidDelay = 2000,
  }) async {
    disconnectCount++;
    states.add(fbp.BluetoothConnectionState.disconnected);
  }

  @override
  bool get isConnected => true;

  @override
  Stream<fbp.BluetoothConnectionState> get connectionState => states.stream;

  @override
  Future<List<fbp.BluetoothService>> discoverServices({
    bool subscribeToServicesChanged = true,
    int timeout = 15,
  }) async {
    discoveryCount++;
    return [
      _FakeService('1800', [_FakeCharacteristic([])]),
      _FakeService('4fafc201-1fb5-459e-8fcc-c5c9c331914b', [
        characteristic,
        if (settings != null) settings!,
      ]),
    ];
  }
}

class _FakeService extends Fake implements fbp.BluetoothService {
  _FakeService(String uuid, this.characteristics)
      : serviceUuid = fbp.Guid(uuid);

  @override
  final fbp.Guid serviceUuid;
  @override
  final List<fbp.BluetoothCharacteristic> characteristics;
}

class _FakeCharacteristic extends Fake implements fbp.BluetoothCharacteristic {
  _FakeCharacteristic(
    this.reads, {
    String uuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a8',
  }) : characteristicUuid = fbp.Guid(uuid);

  final List<List<int>> reads;
  final writes = <List<int>>[];
  int readCount = 0;
  int? failWriteAt;
  Completer<void>? onCommit;
  Completer<List<int>>? saved;
  bool _writing = false;

  @override
  final fbp.Guid characteristicUuid;
  @override
  final properties =
      const fbp.CharacteristicProperties(read: true, write: true);

  @override
  Future<List<int>> read({int timeout = 15}) async {
    expect(_writing, isFalse);
    final response = reads[readCount++];
    return response[0] == 0x50 && response.last == 0x02 && saved != null
        ? await saved!.future
        : response;
  }

  @override
  Future<void> write(
    List<int> value, {
    bool withoutResponse = false,
    bool allowLongWrite = false,
    int timeout = 15,
  }) async {
    expect(withoutResponse, isFalse);
    expect(_writing, isFalse);
    if (writes.length == failWriteAt) throw StateError('Transfer interrupted');
    _writing = true;
    await Future<void>.value();
    writes.add(List.of(value));
    _writing = false;
    if (value.first == 0x72) onCommit?.complete();
  }
}
