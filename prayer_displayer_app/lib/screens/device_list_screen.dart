import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;
import 'package:prayer_displayer_app/services/bluetooth_service.dart';
import 'package:prayer_displayer_app/services/prayer_service.dart';

/// Widget for displaying a list of Bluetooth devices
class DeviceListScreen extends StatefulWidget {
  @override
  _DeviceListScreenState createState() => _DeviceListScreenState();
}

class _DeviceListScreenState extends State<DeviceListScreen> {
  final BleService _bleService = BleService();
  final PrayerService _prayerService = PrayerService();
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    _setupScanResultsListener();
  }

  /// Setup the listener for scan results
  void _setupScanResultsListener() {
    fbp.FlutterBluePlus.scanResults.listen((results) {
      setState(() {
        _bleService.isScanning = false;
        
        // Process scan results
        for (fbp.ScanResult result in results) {
          if (result.device.platformName == "PrayerDisplayer" &&
              !_bleService.devices.contains(result.device)) {
            _bleService.devices.add(result.device);
            print("Found a device: ${result.device.platformName}");
          }
        }
      });
    });
  }

  /// Start scanning for Bluetooth devices
  void _startScan() async {
    setState(() {
      isLoading = true;
    });

    try {
      await _bleService.startScanning();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error scanning: $e"))
      );
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  /// Connect to a device and show a confirmation dialog
  void _connectToDevice(fbp.BluetoothDevice device) async {
    setState(() {
      isLoading = true;
    });

    try {
      await _bleService.connectToDevice(device);
      
      if (mounted) {
        _showConnectedDialog(device);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Connection error: $e"))
        );
      }
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  /// Show a dialog confirming successful connection
  void _showConnectedDialog(fbp.BluetoothDevice device) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Connected'),
          content: Text('You have connected to ${device.platformName}'),
          actions: <Widget>[
            TextButton(
              child: const Text('OK'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  /// Send prayer timings to a device
  void _sendPrayerTimings(fbp.BluetoothDevice device) async {
    setState(() {
      isLoading = true;
    });

    try {
      // Get and process prayer timings
      await _prayerService.getPrayerTimings();
      
      // Send timings to device
      await _prayerService.sendTimingsToDevice(device);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Prayer timings sent successfully"))
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error sending prayer timings: $e"))
        );
      }
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  /// Show a dialog to enter and send a custom message
  void _showSendMessageDialog(fbp.BluetoothDevice device) {
    String message = '';
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Enter text to send'),
          content: TextField(
            decoration: InputDecoration(
              hintText: 'Enter your message'
            ),
            onChanged: (value) {
              message = value;
            },
          ),
          actions: <Widget>[
            TextButton(
              child: Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('Send'),
              onPressed: () async {
                Navigator.of(context).pop();
                
                if (message.isNotEmpty) {
                  try {
                    await _bleService.sendMessage(device, message);
                    
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("Message sent successfully"))
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("Error sending message: $e"))
                      );
                    }
                  }
                }
              },
            ),
          ],
        );
      },
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bluetooth Devices'),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          // Main content
          _bleService.devices.isEmpty
              ? Center(child: Text('No devices found. Tap Scan to begin.'))
              : ListView.builder(
                  itemCount: _bleService.devices.length,
                  itemBuilder: (context, index) {
                    return DeviceListItem(
                      device: _bleService.devices[index],
                      onConnect: _connectToDevice,
                      onSendTimings: _sendPrayerTimings,
                      onSendMessage: _showSendMessageDialog,
                    );
                  },
                ),
          
          // Loading indicator
          if (isLoading)
            Container(
              color: Colors.black.withOpacity(0.3),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _bleService.isScanning ? null : _startScan,
        tooltip: 'Scan for devices',
        child: const Text('Scan'),
      ),
    );
  }

  @override
  void dispose() {
    _bleService.dispose();
    super.dispose();
  }
}

/// Widget for displaying a single device list item
class DeviceListItem extends StatelessWidget {
  final fbp.BluetoothDevice device;
  final Function(fbp.BluetoothDevice) onConnect;
  final Function(fbp.BluetoothDevice) onSendTimings;
  final Function(fbp.BluetoothDevice) onSendMessage;

  const DeviceListItem({
    Key? key,
    required this.device,
    required this.onConnect,
    required this.onSendTimings,
    required this.onSendMessage,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              device.platformName,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              'ID: ${device.remoteId}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton(
                  onPressed: () => onConnect(device),
                  child: const Text('Connect'),
                ),
                ElevatedButton(
                  onPressed: () => onSendTimings(device),
                  child: const Text('Send Timings'),
                ),
                ElevatedButton(
                  onPressed: () => onSendMessage(device),
                  child: const Text('Send Message'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
