import 'package:field_counter/main.dart';
import 'package:field_counter/model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Empty day, quick counter, long press, outside tap, hide', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = Store()..autoCheck = false;
    await tester.pumpWidget(FieldCounter(store: s));
    await tester.pumpAndSettle();
    expect(find.text('План на день пуст'), findsOneWidget);
    await tester.tap(find.text('Свой счётчик'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Первый');
    await tester.tap(find.text('Добавить'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Добавить'));
    await tester.pumpAndSettle();
    expect(s.exercises.single.total, 1);
    await tester.longPress(find.text('Первый'));
    await tester.pumpAndSettle();
    expect(find.text('Скрыть на сегодня'), findsOneWidget);
    await tester.tapAt(const Offset(20, 50));
    await tester.pumpAndSettle();
    expect(s.active(), hasLength(1));
    await tester.longPress(find.text('Первый'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Скрыть на сегодня'));
    await tester.pumpAndSettle();
    expect(s.active(), isEmpty);
    expect(s.exercises.single.total, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
