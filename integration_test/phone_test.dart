import 'dart:io';

import 'package:field_counter/database.dart';
import 'package:field_counter/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:drift/native.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('on-device daily counter survives SQLite reopen', (tester) async {
    final dir = await Directory.systemTemp.createTemp('field-smoke-');
    final file = File('${dir.path}/test.db');
    final db = FieldDatabase(NativeDatabase.createInBackground(file));
    final store = await db.readStore()
      ..autoCheck = false;
    await tester.pumpWidget(FieldCounter(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Свой счётчик'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Практика');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Добавить'));
    await tester.tap(find.text('Добавить'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Добавить'));
    await tester.pumpAndSettle();
    expect(store.exercises.single.total, 1);
    await db.persist(store);
    await db.close();
    await tester.pumpWidget(const SizedBox());
    final reopened = FieldDatabase(NativeDatabase.createInBackground(file));
    final next = await reopened.readStore();
    expect(next.active().single.total, 1);
    await tester.pumpWidget(FieldCounter(store: next));
    await tester.pumpAndSettle();
    expect(find.text('Практика'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await reopened.close();
    await dir.delete(recursive: true);
  });
}
