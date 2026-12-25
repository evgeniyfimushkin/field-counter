import 'package:field_counter/main.dart';
import 'package:field_counter/orbit.dart';
import 'package:field_counter/model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'previous days count towards the single goal and cannot be subtracted today',
    (tester) async {
      final s = Store(clock: () => DateTime(2026, 1, 15))..autoCheck = false;
      final x = s.addExercise(s.addFolder('Тренинг').id, 'Приседания', 3, 25);
      s.setCount(x.id, '2026-01-14', 15);
      s.toggle(x.id);
      await tester.pumpWidget(FieldCounter(store: s));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Убавить'));
      await tester.pumpAndSettle();
      expect(x.total, 15);
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byTooltip('Добавить'));
        await tester.pump();
      }
      expect(find.text('20 / 25', findRichText: true), findsOneWidget);
      expect(find.text('Сегодня +5'), findsOneWidget);
      expect(x.history['2026-01-14'], 15);
      await tester.pumpWidget(const SizedBox());
    },
  );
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
    expect(find.text('Цель на день'), findsNothing);
    await tester.enterText(find.byType(TextFormField).last, 'Описание');
    await tester.tap(find.text('Добавить'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Добавить'));
    await tester.pumpAndSettle();
    expect(s.exercises.single.total, 1);
    expect(s.exercises.single.description, 'Описание');
    expect(s.exercises.single.goal, s.exercises.single.totalGoal);
    await tester.tap(find.text('Первый'));
    await tester.pumpAndSettle();
    expect(find.byType(OrbitPage), findsOneWidget);
    await tester.tap(find.text('День').first);
    await tester.pumpAndSettle();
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
