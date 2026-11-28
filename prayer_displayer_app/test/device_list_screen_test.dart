import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_displayer_app/screens/device_list_screen.dart';

void main() {
  testWidgets('Send prayer times fits a narrow screen with large text',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var sentTimings = false;
    var editedHours = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 280,
                child: SingleChildScrollView(
                  child: DeviceListItem(
                    device: BluetoothDevice.fromId('00:00:00:00:00:01'),
                    isConnected: true,
                    isBusy: false,
                    onConnect: () {},
                    onSendTimings: () => sentTimings = true,
                    onEditDisplayOffHours: () => editedHours = true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final sendTimings = find.widgetWithText(FilledButton, 'Send prayer times');
    expect(find.text('Connected'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tester.tap(sendTimings);
    expect(sentTimings, isTrue);
    final editHours = find.widgetWithText(OutlinedButton, 'Screen-off hours');
    await tester.ensureVisible(editHours);
    await tester.tap(editHours);
    expect(editedHours, isTrue);
    semantics.dispose();
  });
}
