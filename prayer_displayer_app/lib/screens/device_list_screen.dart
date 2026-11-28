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
      _showFeedback(failure);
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
                      action: () async {
                        await _prayerService.getPrayerTimings();
                        await _prayerService.sendTimingsToDevice(device);
                      },
                    ),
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

  const DeviceListItem({
    super.key,
    required this.device,
    required this.isConnected,
    required this.isBusy,
    required this.onConnect,
    required this.onSendTimings,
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
          ],
        ),
      ),
    );
  }
}
