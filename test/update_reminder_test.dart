import 'dart:async';
import 'dart:io';

import 'package:field_counter/model.dart';
import 'package:field_counter/update_reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final release = (
  version: '1.2.0',
  bytes: 2097152,
  notes: '### Changes\nBetter navigation',
  url: Uri.parse('https://example.org'),
  sha256: 'a' * 64,
);

class Marker implements File {
  String? value;
  @override
  Future<bool> exists() async => value != null;
  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName == #readAsString) return Future.value(value!);
    if (call.memberName == #writeAsString) {
      value = call.positionalArguments.first as String;
      return Future<File>.value(this);
    }
    return super.noSuchMethod(call);
  }
}

void main() {
  testWidgets('Only a shown update consumes a local date across restarts', (
    tester,
  ) async {
    var date = DateTime(2026, 12, 28, 23, 59);
    final store = Store(clock: () => date)..autoCheck = false;
    final marker = Marker();
    var checks = 0;
    UpdateReminder create() => UpdateReminder(
      marker: marker,
      lookup: () async {
        checks++;
        if (checks == 1) throw const SocketException('offline');
        return ('1.0.0', checks == 2 ? null : release);
      },
    );
    final reminder = create();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final context = tester.element(find.byType(Scaffold));
    Future<void> check(UpdateReminder target) async {
      unawaited(target.check(context, store));
      await tester.pumpAndSettle();
    }

    await check(reminder);
    expect(checks, 0);
    store.autoCheck = true;
    await check(reminder);
    await check(reminder);
    expect(marker.value, isNull);
    expect(checks, 2);
    expect(find.byType(UpdateDialog), findsNothing);
    await check(reminder);
    expect(find.text('Доступно обновление'), findsOneWidget);
    expect(find.textContaining('v1.0.0 → v1.2.0'), findsOneWidget);
    expect(find.text('Обновиться'), findsOneWidget);
    expect(marker.value, '2026-12-28');
    await tester.tap(find.text('Позже'));
    await tester.pumpAndSettle();
    final restarted = create();
    await check(restarted);
    expect(checks, 3);
    expect(find.byType(UpdateDialog), findsNothing);
    date = date.add(const Duration(minutes: 2));
    await check(restarted);
    expect(find.byType(UpdateDialog), findsOneWidget);
    expect(marker.value, '2026-12-29');
  });

  for (final manual in [false, true]) {
    testWidgets('Direct download and progress, manual=$manual', (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final result = Completer<File>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UpdateDialog(
              version: '1.0.0',
              release: release,
              english: true,
              startNow: manual,
              download: (r, progress) {
                calls++;
                progress(.42);
                return result.future;
              },
            ),
          ),
        ),
      );
      expect(find.text('Update available'), findsOneWidget);
      if (!manual) {
        expect(calls, 0);
        await tester.tap(find.text('Update'));
        await tester.pump();
      }
      expect(calls, 1);
      expect(find.text('Downloading · 42%'), findsOneWidget);
      result.completeError(const FormatException());
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('SHA-256'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);
    });
  }
}
