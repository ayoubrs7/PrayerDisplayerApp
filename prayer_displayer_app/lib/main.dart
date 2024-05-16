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

  List<BluetoothDevice> devices = [];

  @override
  void initState() {
    super.initState();
    startScanning();
  }

  void startScanning() async {
    devices.clear();
    await FlutterBluePlus.startScan(withNames: ["PrayerDisplayer"], timeout: Duration(seconds: 4));
    FlutterBluePlus.scanResults.listen((event) async {
      for (ScanResult result in event) {
        if (result.device.platformName == "PrayerDisplayer") {
          setState(() {
            print("Found a device: ${result.device}");
            devices = [result.device];
          });
          await result.device.connect();

          await result.device.requestMtu(512);

          print("Connected to device: ${result.device}");
          List<BluetoothService> services =
              await result.device.discoverServices();
          services.forEach((service) async {
            var characteristics = service.characteristics;
            for (BluetoothCharacteristic c in characteristics) {
              if(c.characteristicUuid.toString().length > 5){
                print("writing to characteristic: ${c}");
                // write Prayer Displayer is ON !
                await c.write([0x50, 0x72, 0x61, 0x79, 0x65, 0x72, 0x20, 0x44, 0x69, 0x73, 0x70, 0x6c, 0x61, 0x79, 0x65, 0x72, 0x20, 0x69, 0x73, 0x20, 0x4f, 0x4e, 0x20, 0x21]);
              }

            }
          });

          FlutterBluePlus.stopScan();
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
              title: Text(devices[index].toString()),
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
            startScanning();
          },
          child: Icon(Icons.add),
        ));
  }

  @override
  void dispose() {
    FlutterBluePlus.stopScan();
    super.dispose();
  }
}
