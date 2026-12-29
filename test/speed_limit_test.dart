import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speed_ometer/components/speed_limit.dart';

void main() {
  test('limits use the same units as the gauge', () {
    expect(parseLimit(' 10,5 ', 'm/s'), 10.5);
    expect(parseLimit('36', 'km/h'), 10);
    expect(parseLimit('50', 'miles/h'), 22.352);
    expect(speedInUnit(22.352, 'miles/h'), 50);
    expect(speedInUnit(10, 'km/h'), 36);
    expect(parseLimit('50', 'knots'), isNull);
  });

  test('rejects invalid input and unavailable GPS fixes', () {
    for (final text in ['', ' ', '0', '-1', 'NaN', 'Infinity', '1e3', '2..3']) {
      expect(parseLimit(text, 'm/s'), isNull, reason: text);
    }
    expect(averageSpeed(9, 11), 10);
    expect(averageSpeed(-1, 11), isNull);
    expect(averageSpeed(10, double.nan), isNull);
    expect(averageSpeed(double.infinity, 0), isNull);
  });

  testWidgets('one warning per excursion, with a unit change and invalid edit',
      (tester) async {
    final gps = StreamController<double>();
    addTearDown(gps.close);
    final warning = find.textContaining('Speed limit exceeded');

    Future<void> dashboard(String unit) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpeedLimitBar(unit: unit, speeds: gps.stream),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> reading(double speed, Matcher expected) async {
      gps.add(speed);
      await tester.pumpAndSettle();
      expect(warning, expected);
    }

    await dashboard('km/h');
    final target = tester.getSize(find.byType(InkWell));
    expect(target.height, greaterThanOrEqualTo(48));
    await reading(12, findsNothing);
    await tester.tap(find.text('Speed limit: Off'));
    await tester.pumpAndSettle();
    expect(find.text('Speed limit (km/h)'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '36');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);

    final original = tester.element(warning);
    await reading(12, findsOneWidget);
    await reading(13, findsOneWidget);
    expect(tester.element(warning), same(original));
    await dashboard('m/s');
    expect(find.text('Speed limit exceeded: 10.0 m/s'), findsOneWidget);
    await reading(10, findsNothing);
    await reading(10.01, findsOneWidget);
    await reading(9, findsNothing);
    await reading(11, findsOneWidget);

    await tester.tap(warning);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.tap(find.text('Set limit'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a number above zero'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);

    await tester.tap(warning);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();
    await reading(15, findsNothing);
    expect(find.text('Speed limit: Off'), findsOneWidget);
  });
}
