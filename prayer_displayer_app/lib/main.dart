import 'dart:convert';
import 'dart:ffi';

import 'package:flutter/material.dart';
import 'dart:math';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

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
  DateTime currentTime = DateTime.now();
  List<BluetoothDevice> devices = [];

  List<List<int>> prayerTimings = [];

  List<int> stringToUnicode(String input) {
    return input.codeUnits;
  }

  void sendData(BluetoothDevice device, List<int> data) async {
    List<BluetoothService> services = await device.discoverServices();
    services.forEach((service) async {
      var characteristics = service.characteristics;
      for (BluetoothCharacteristic c in characteristics) {
        if (c.characteristicUuid.toString().length > 5) {
          print("writing to characteristic: ${c}");
          await c.write(data);
        }
      }
    });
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

  void updatePrayerTimings(String responseBody) {
    prayerTimings.clear();
    var result = jsonDecode(responseBody);
    var data = result["data"];
    for (var day in data) {
      var timings = day["timings"];
      var date = day["date"]["gregorian"];
      List<int> timingsList = [];
      timingsList.add(0x42);
      timingsList.add(int.parse(date["day"]));
      timingsList.add(date["month"]["number"]);
      // split the 2 first digits of the year
      timingsList.add(int.parse(date["year"].substring(0, 2)));
      // split the 2 last digits of the year
      timingsList.add(int.parse(date["year"].substring(2, 4)));

      for (var key in timings.keys) {
        if (key == "Sunrise" ||
            key == "Sunset" ||
            key == "Midnight" ||
            key == "Firstthird" ||
            key == "Lastthird" ||
            key == "Imsak") {
          continue;
        }
        var time = timings[key];
        var timeSplit = time.split(":");
        timingsList.add(int.parse(timeSplit[0]));
        timeSplit = timeSplit[1].split(" ");
        timingsList.add(int.parse(timeSplit[0]));
      }
      prayerTimings.add(timingsList);
    }
  }

  void getPrayerTimings() async {
    currentTime = DateTime.now();
    var city;
    var country;

    var position = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high)
        .timeout(Duration(seconds: 5));
    try {
      List<Placemark> placemarks =
          await placemarkFromCoordinates(position.latitude, position.longitude);
      print("Placemark: ${placemarks[0].toJson()}");
      country = placemarks[0].country;
      city = placemarks[0].locality;
    } catch (e) {
      print("Failed to get placemark: ${e}");
    }

    final url =
        "http://api.aladhan.com/v1/calendarByCity/${currentTime.year}/${currentTime.month}?city=${city}&country=${country}";
    final response = await http.get(Uri.parse(url));
    if (response.statusCode == 200) {
      var data = response.body;
      updatePrayerTimings(data);
    } else {
      print("Failed to get prayer timings: ${response.statusCode}");
    }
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
                            title: const Text('Connected'),
                            content: Text(
                                'You have connected to ${devices[index].toString()}'),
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
                    },
                    child: const Text('Connect'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      getPrayerTimings();

                      var now = DateTime.now();
                      sendData(devices[index], [
                        0x20,
                        now.hour,
                        now.minute,
                        now.second,
                        now.day,
                        now.month,
                        int.parse(now.year.toString().substring(0, 2)),
                        int.parse(now.year.toString().substring(2, 4))
                      ]);

                      int numDays = prayerTimings.length;
                      sendData(devices[index], [0x69, numDays]);

                      for (var timing in prayerTimings) {
                        sendData(devices[index], timing);
                      }
                      sendData(devices[index], [0x88]);
                      // devices[index].disconnect();
                      // setState(() {
                      //   devices.removeAt(index);
                      // });
                    },
                    child: const Text('Disconnect'),
                  ),
                  // ElevatedButton(
                  //   onPressed: () {
                  //     getPrayerTimings().then((value) {
                  //       sendMessages(devices[index], value);
                  //     });
                  //   },
                  //   child: Text('Get Prayer Timings'),
                  // ),
                  // ElevatedButton(
                  //   onPressed: () {
                  //     showDialog(
                  //       context: context,
                  //       builder: (BuildContext context) {
                  //         String inputText = '';
                  //         return AlertDialog(
                  //           title: const Text('Enter text to send'),
                  //           content: TextField(
                  //             onChanged: (value) {
                  //               inputText = value;
                  //             },
                  //           ),
                  //           actions: <Widget>[
                  //             TextButton(
                  //               child: const Text('Send'),
                  //               onPressed: () {
                  //                 sendMessages(devices[index], inputText);
                  //                 Navigator.of(context).pop();
                  //               },
                  //             ),
                  //           ],
                  //         );
                  //       },
                  //     );
                  //   },
                  //   child: const Text('Send Text'),
                  // ),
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
            // getPrayerTimings();
            if (!isScanning) {
              startScanning();
            } else {
              FlutterBluePlus.stopScan();
            }
          },
          child: const Text('Scan'),
        ));
  }

  @override
  void dispose() {
    FlutterBluePlus.stopScan();
    super.dispose();
  }
}
