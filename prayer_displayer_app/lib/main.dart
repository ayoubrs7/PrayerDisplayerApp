import 'package:flutter/material.dart';
import 'dart:math';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

void main() {
  runApp(MaterialApp(
    home: Home(),
  ));
}

class Home extends StatefulWidget {
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  bool test = true;
  bool isScanning = false;
  List<BluetoothDevice> devices = [];

  List<int> stringToUnicode(String input) {
    return input.codeUnits;
  }

  void sendMessages(BluetoothDevice device, String message) async {
    List<BluetoothService> services = await device.discoverServices();
    services.forEach((service) async {
      var characteristics = service.characteristics;
      for (BluetoothCharacteristic c in characteristics) {
        if (c.characteristicUuid.toString().length > 5) {
          print("writing to characteristic: ${c}");
          await c.write(stringToUnicode(message));
        }
      }
    });
  }

  void connectToDevice(BluetoothDevice device) async {
    await device.connect();
    await device.requestMtu(512);
    print("Connected to device: ${device}");
  
  }

  void startScanning() async {
    isScanning = true;
    setState(() {
      devices.clear();
    });

    await FlutterBluePlus.startScan(
        withNames: ["PrayerDisplayer"], timeout: Duration(seconds: 4));
    FlutterBluePlus.scanResults.listen((event) async {
      isScanning = false;
      for (ScanResult result in event) {
        if (result.device.platformName == "PrayerDisplayer" &&
            !devices.contains(result.device)) {
          setState(() {
            print("Found a device: ${result.device}");
            devices.add(result.device);
          });
          return;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
          title: Text('Prayer Displayer title $test'),
          centerTitle: true,
        ),

body: ListView.builder(
  itemCount: devices.length,
  itemBuilder: (context, index) {
    return ListTile(
      title: Text(devices[index].platformName),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ElevatedButton(
            onPressed: () {
              connectToDevice(devices[index]);
              showDialog(
                context: context,
                builder: (BuildContext context) {
                  return AlertDialog(
                    title: Text('Connected'),
                    content: Text(
                        'You have connected to ${devices[index].toString()}'),
                    actions: <Widget>[
                      TextButton(
                        child: Text('OK'),
                        onPressed: () {
                          Navigator.of(context).pop();
                        },
                      ),
                    ],
                  );
                },
              );
            },
            child: Text('Connect'),
          ),
          ElevatedButton(
            onPressed: () {
              devices[index].disconnect();
              setState(() {
                devices.removeAt(index);
              });
            },
            child: Text('Disconnect'),
          ),
          ElevatedButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (BuildContext context) {
                  String inputText = '';
                  return AlertDialog(
                    title: Text('Enter text to send'),
                    content: TextField(
                      onChanged: (value) {
                        inputText = value;
                      },
                    ),
                    actions: <Widget>[
                      TextButton(
                        child: Text('Send'),
                        onPressed: () {
                          // Replace this with the code to send the input text
                          // For example:
                          // sendTextToDevice(devices[index], inputText);
                          sendMessages(devices[index], inputText);
                          Navigator.of(context).pop();
                        },
                      ),
                    ],
                  );
                },
              );
            },
            child: Text('Send Text'),
          ),
        ],
      ),
    );
  },
),

        // body: Container(
        //   color: Colors.grey[400],
        //   child: Text('Hello there!'),
        //   padding: EdgeInsets.all(20.0),
        // ),

        floatingActionButton: FloatingActionButton(
          onPressed: () {
            if (!isScanning) {
              startScanning();
            } else {
              FlutterBluePlus.stopScan();
            }
          },
          child: Text('Scan'),
        ));
  }

  @override
  void dispose() {
    FlutterBluePlus.stopScan();
    super.dispose();
  }
}
