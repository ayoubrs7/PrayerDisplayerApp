import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;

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

  /// Connect to a Bluetooth device
  Future<void> connectToDevice(fbp.BluetoothDevice device) async {
    try {
      await device.connect();
      await device.requestMtu(512);
      print("Connected to device: ${device.platformName}");
    } catch (e) {
      print("Error connecting to device: $e");
      rethrow;
    }
  }

  /// Send raw data to a connected device
  Future<void> sendData(fbp.BluetoothDevice device, List<int> data) async {
    try {
      List<fbp.BluetoothService> services = await device.discoverServices();
      for (var service in services) {
        var characteristics = service.characteristics;
        for (fbp.BluetoothCharacteristic c in characteristics) {
          // Only write to valid characteristics
          if (c.characteristicUuid.toString().length > 5) {
            print("Writing to characteristic: $c");
            await c.write(data);
          }
        }
      }
    } catch (e) {
      print("Error sending data: $e");
      rethrow;
    }
  }

  /// Dispose of resources
  void dispose() {
    stopScan();
  }
}
