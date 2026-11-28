import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;
import 'package:prayer_displayer_app/services/bluetooth_service.dart';
import 'package:prayer_displayer_app/services/prayer_service.dart';

class DeviceListScreen extends StatefulWidget {
  const DeviceListScreen({super.key});

  @override
  State<DeviceListScreen> createState() => _DeviceListScreenState();
}

class _DeviceListScreenState extends State<DeviceListScreen> {
  final BleService _bleService = BleService();
  final PrayerService _prayerService = PrayerService();
  late final StreamSubscription<List<fbp.ScanResult>> _scanSubscription;
  String? _operation;
  bool _hasScanned = false;

  @override
  void initState() {
    super.initState();
    _hasScanned = _bleService.devices.isNotEmpty;
    _scanSubscription = fbp.FlutterBluePlus.onScanResults.listen(
      (results) {
        setState(() {
          for (final result in results) {
            if (result.device.platformName == 'PrayerDisplayer' &&
                !_bleService.devices.contains(result.device)) {
              _bleService.devices.add(result.device);
            }
          }
        });
      },
      onError: (Object error) {
        debugPrint('Bluetooth scan: $error');
        _showFeedback('Scan failed. Check Bluetooth and try again.');
      },
    );
  }

  @override
  void dispose() {
    _scanSubscription.cancel();
    _bleService.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    await _runAction(
      status: 'Scanning for displayers…',
      failure: 'Scan failed. Check Bluetooth and try again.',
      action: _bleService.startScanning,
    );
    if (mounted) setState(() => _hasScanned = true);
  }

  Future<void> _runAction({
    required String status,
    required String failure,
    required Future<void> Function() action,
    String? success,
  }) async {
    if (_operation != null) return;
    setState(() => _operation = status);

    try {
      await action();
      if (success != null) _showFeedback(success);
    } catch (error) {
      debugPrint('$status $error');
      _showFeedback(error is ScheduleSyncException ? error.message : failure);
    } finally {
      if (mounted) setState(() => _operation = null);
    }
  }

  void _showFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editDisplayOffHours(fbp.BluetoothDevice device) async {
    DisplayOffHours? hours;
    var loaded = false;
    await _runAction(
      status: 'Reading screen-off hours…',
      failure:
          'Could not read screen-off hours. Check the connection and try again.',
      action: () async {
        hours = await _bleService.readDisplayOffHours(device);
        loaded = true;
      },
    );
    if (!mounted || !loaded) return;

    final result = await showDialog<({DisplayOffHours? hours})>(
      context: context,
      builder: (context) => _DisplayOffHoursDialog(hours: hours),
    );
    if (!mounted || result == null) return;

    await _runAction(
      status: 'Saving screen-off hours…',
      failure:
          'Could not save screen-off hours. Check the connection and try again.',
      success: result.hours == null
          ? 'Screen-off schedule disabled.'
          : 'Screen-off hours saved on the displayer.',
      action: () => _bleService.saveDisplayOffHours(device, result.hours),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final devices = _bleService.devices;

    return Scaffold(
      appBar: AppBar(title: const Text('Bluetooth Devices')),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: _operation == null ? _scan : null,
                icon: const Icon(Icons.bluetooth_searching),
                label: const Text('Scan for devices'),
              ),
            ),
            if (_operation case final status?) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(status, style: theme.textTheme.bodyMedium),
              ),
            ],
            const SizedBox(height: 20),
            if (devices.isEmpty && _operation == null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.bluetooth, color: colors.primary, size: 28),
                      const SizedBox(height: 12),
                      Semantics(
                        header: true,
                        child: Text(
                          _hasScanned
                              ? 'No displayers found'
                              : 'Find your displayer',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Turn on your PrayerDisplayer and keep it nearby while you scan.',
                      ),
                    ],
                  ),
                ),
              ),
            for (final device in devices)
              Padding(
                key: ValueKey(device.remoteId),
                padding: const EdgeInsets.only(bottom: 12),
                child: StreamBuilder<fbp.BluetoothConnectionState>(
                  stream: device.connectionState,
                  initialData: device.isConnected
                      ? fbp.BluetoothConnectionState.connected
                      : fbp.BluetoothConnectionState.disconnected,
                  builder: (context, snapshot) => DeviceListItem(
                    device: device,
                    isConnected:
                        snapshot.data == fbp.BluetoothConnectionState.connected,
                    isBusy: _operation != null,
                    onConnect: () => _runAction(
                      status: 'Connecting to ${device.platformName}…',
                      failure:
                          'Could not connect. Keep the displayer nearby and try again.',
                      action: () => _bleService.connectToDevice(device),
                    ),
                    onSendTimings: () => _runAction(
                      status: 'Sending prayer times…',
                      failure:
                          'Could not send prayer times. Check the connection and try again.',
                      success: 'Prayer times sent.',
                      action: () => _prayerService.sendTimingsToDevice(device),
                    ),
                    onEditDisplayOffHours: () => _editDisplayOffHours(device),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class DeviceListItem extends StatelessWidget {
  final fbp.BluetoothDevice device;
  final bool isConnected;
  final bool isBusy;
  final VoidCallback onConnect;
  final VoidCallback onSendTimings;
  final VoidCallback onEditDisplayOffHours;

  const DeviceListItem({
    super.key,
    required this.device,
    required this.isConnected,
    required this.isBusy,
    required this.onConnect,
    required this.onSendTimings,
    required this.onEditDisplayOffHours,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = device.platformName;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                name.isEmpty ? 'PrayerDisplayer' : name,
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              device.remoteId.toString(),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                isConnected ? 'Connected' : 'Disconnected',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: isConnected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed:
                  isBusy ? null : (isConnected ? onSendTimings : onConnect),
              child: Text(
                isConnected ? 'Send prayer times' : 'Connect',
                textAlign: TextAlign.center,
              ),
            ),
            if (isConnected)
              OutlinedButton(
                onPressed: isBusy ? null : onEditDisplayOffHours,
                child:
                    const Text('Screen-off hours', textAlign: TextAlign.center),
              ),
          ],
        ),
      ),
    );
  }
}

class _DisplayOffHoursDialog extends StatefulWidget {
  const _DisplayOffHoursDialog({required this.hours});

  final DisplayOffHours? hours;

  @override
  State<_DisplayOffHoursDialog> createState() => _DisplayOffHoursDialogState();
}

class _DisplayOffHoursDialogState extends State<_DisplayOffHoursDialog> {
  late bool _enabled = widget.hours != null;
  late TimeOfDay _off = _timeOfDay(widget.hours?.offMinute ?? 22 * 60);
  late TimeOfDay _on = _timeOfDay(widget.hours?.onMinute ?? 6 * 60);

  static TimeOfDay _timeOfDay(int minutes) =>
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);

  Future<void> _pickTime({required bool isOffTime}) async {
    final time = await showTimePicker(
      context: context,
      initialTime: isOffTime ? _off : _on,
      helpText: isOffTime ? 'Screen off at' : 'Screen on at',
    );
    if (!mounted || time == null) return;
    setState(() {
      if (isOffTime) {
        _off = time;
      } else {
        _on = time;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final sameTime = _off == _on;
    final hours = (
      offMinute: _off.hour * 60 + _off.minute,
      onMinute: _on.hour * 60 + _on.minute,
    );
    return AlertDialog(
      title: const Text('Screen-off hours'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Repeat every day'),
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
          ),
          if (_enabled) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Screen off at'),
              subtitle: Text(_off.format(context)),
              onTap: () => _pickTime(isOffTime: true),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Screen on at'),
              subtitle: Text(hours.onMinute < hours.offMinute
                  ? '${_on.format(context)} (next day)'
                  : _on.format(context)),
              onTap: () => _pickTime(isOffTime: false),
            ),
            if (sameTime) const Text('Choose different off and on times.'),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _enabled && sameTime
              ? null
              : () => Navigator.pop(context, (hours: _enabled ? hours : null)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
