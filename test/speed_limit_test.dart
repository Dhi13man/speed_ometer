import 'dart:async';
import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:speed_ometer/components/speed_limit.dart';
import 'package:speed_ometer/screens/dash_screen.dart';

/// Mock GPS: each [drive] call emits one reading.
class _FakeGps extends GeolocatorPlatform {
  final StreamController<Position> _readings = StreamController<Position>();
  double _speed = 0;

  Position get _position => Position(
        longitude: 0,
        latitude: 0,
        timestamp: null,
        accuracy: 0,
        altitude: 0,
        heading: 0,
        speed: _speed,
        speedAccuracy: 0,
      );

  Future<void> drive(WidgetTester tester, double metersPerSecond) async {
    _speed = metersPerSecond;
    _readings.add(_position);
    await tester.pump();
    await tester.pump();
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      _readings.stream;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async =>
      _position;
}

void main() {
  late _FakeGps gps;
  late List<String> announcements;

  setUp(() {
    gps = _FakeGps();
    GeolocatorPlatform.instance = gps;
    announcements = <String>[];
    SharedPreferences.setMockInitialValues(<String, Object>{
      'isTTSActive': false,
    });
  });

  Future<void> show(WidgetTester tester, String unit) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (MethodCall call) async => 1,
    );
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (Object? message) async {
        final Map<Object?, Object?> event = message! as Map<Object?, Object?>;
        if (event['type'] == 'announce') {
          final Map<Object?, Object?> data =
              event['data']! as Map<Object?, Object?>;
          announcements.add(data['message']! as String);
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: DashScreen(unit: unit))),
    );
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  Future<void> enter(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
  }

  final Finder alert = find.textContaining('Speed limit exceeded');

  testWidgets('alerts once above the limit and again only after dropping below',
      (WidgetTester tester) async {
    await show(tester, 'km/h');
    await enter(tester, '36'); // 36 km/h is 10 m/s

    await gps.drive(tester, 10);
    expect(alert, findsNothing, reason: 'equal is not above');
    expect(announcements, isEmpty);

    await gps.drive(tester, 11);
    await gps.drive(tester, 12);
    await gps.drive(tester, 10);
    await gps.drive(tester, 11);
    expect(alert, findsOneWidget);
    expect(announcements, <String>['Speed limit exceeded: 36 km/h']);

    await gps.drive(tester, 9);
    expect(alert, findsNothing);

    await gps.drive(tester, 11);
    expect(alert, findsOneWidget);
    expect(announcements, hasLength(2));
    await close(tester);
  });

  testWidgets('empty input turns the limit off; invalid input says why',
      (WidgetTester tester) async {
    await show(tester, 'm/s');
    await gps.drive(tester, 20);

    for (final String bad in <String>['abc', '0', '-5', 'Infinity', 'NaN']) {
      await enter(tester, '10');
      expect(alert, findsOneWidget);
      await enter(tester, bad);
      expect(find.text('Enter a number above 0'), findsOneWidget, reason: bad);
      expect(alert, findsNothing, reason: bad);
    }

    await enter(tester, '10');
    await enter(tester, '  ');
    expect(find.text('Enter a number above 0'), findsNothing);
    expect(alert, findsNothing);

    await enter(tester, '12,5'); // decimal comma
    expect(alert, findsOneWidget);
    await close(tester);
  });

  testWidgets('keeps the same physical limit when the shown unit changes',
      (WidgetTester tester) async {
    await show(tester, 'km/h');
    await enter(tester, '36');
    await gps.drive(tester, 11);

    await show(tester, 'm/s');
    expect(find.text('Speed limit (m/s)'), findsOneWidget);
    expect(find.widgetWithText(TextField, '10'), findsOneWidget);
    expect(find.text('Speed limit exceeded: 10 m/s'), findsOneWidget);
    expect(announcements, hasLength(1));
    await close(tester);
  });

  testWidgets('field is labelled for screen readers and fits large text',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    tester.binding.window.physicalSizeTestValue = const Size(320, 640);
    tester.binding.window.devicePixelRatioTestValue = 1;
    tester.binding.window.textScaleFactorTestValue = 3;
    addTearDown(tester.binding.window.clearPhysicalSizeTestValue);
    addTearDown(tester.binding.window.clearDevicePixelRatioTestValue);
    addTearDown(
      tester.binding.window.clearTextScaleFactorTestValue,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: const <Widget>[
              SpeedLimit(speed: 20, unit: 'miles/h'),
            ],
          ),
        ),
      ),
    );
    await enter(tester, '10');

    final SemanticsData field =
        tester.getSemantics(find.byType(TextField)).getSemanticsData();
    expect(field.hasFlag(SemanticsFlag.isTextField), isTrue);
    expect(field.label, 'Speed limit (miles/h)');
    expect(field.value, '10');
    expect(alert, findsOneWidget);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
