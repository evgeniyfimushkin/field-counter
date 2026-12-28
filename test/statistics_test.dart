import 'package:field_counter/model.dart';
import 'package:field_counter/statistics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = '2026-02-11', yesterday = '2026-02-10';
  late Store store;
  late Exercise exercise;
  setUp(() {
    store = Store(clock: () => DateTime(2026, 2, 11)); // Wednesday
    final f = store.addFolder('Практика');
    exercise = store.addExercise(f.id, 'Выпады', 25, 100)..weeklyGoal = 75;
    for (final entry in {
      '2026-01-31': 8,
      '2026-02-08': 5,
      '2026-02-09': 3,
      yesterday: 11,
      today: 18,
    }.entries) {
      store.setCount(exercise.id, entry.key, entry.value);
      store.comments[entry.key] = ['День ${entry.key}', ''];
    }
  });

  Future<void> start(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StatisticsPage(store: store)),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final finder = find.text(label);
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  void checkResult(String value) {
    expect(
      find.descendant(of: find.byType(Flexible), matching: find.text(value)),
      findsOneWidget,
    );
  }

  void checkCount(int n) {
    expect(
      find.descendant(of: find.byType(ListTile), matching: find.text('$n')),
      findsOneWidget,
    );
  }

  testWidgets(
    'Trash and restore refresh results and all-time bounds in place',
    (tester) async {
      store.plans['2026-01-03'] = [exercise.id];
      store.setCount(exercise.id, '2026-01-06', 1);
      store.toggle(exercise.id);
      store.toggle(exercise.id); // Hiding from the day keeps history.
      await start(tester);
      checkResult('18');
      await tap(tester, 'Всё время');
      checkResult('46 / 100');
      expect(find.text('3 янв 2026 — 11 фев 2026 ▾'), findsOneWidget);
      for (final id in [exercise.id, exercise.folderId]) {
        store.trash(id);
        await tester.pumpAndSettle();
        expect(find.text(exercise.title), findsNothing);
        expect(
          find.text('За этот период пока нет результатов'),
          findsOneWidget,
        );
        expect(find.text('31 янв 2026 — 11 фев 2026 ▾'), findsOneWidget);
        checkCount(5);
        store.restore(id);
        await tester.pumpAndSettle();
        checkResult('46 / 100');
        expect(find.text('3 янв 2026 — 11 фев 2026 ▾'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'Past plans and result editor exclude exercises in trashed folders',
    (tester) async {
      store.plans[yesterday] = [exercise.id];
      await start(tester);
      await tap(tester, '11 фев 2026 ▾');
      await tap(tester, '10');
      await tap(tester, '10 фев 2026 ▴');
      checkResult('11');
      store.trash(exercise.folderId);
      await tester.pumpAndSettle();
      expect(find.text(exercise.title), findsNothing);
      expect(find.text('Изменить результаты'), findsNothing);
      store.addExercise(store.addFolder('Разминка').id, 'Наклоны', 5, 5);
      await tester.pumpAndSettle();
      await tap(tester, 'Изменить результаты');
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Наклоны'), findsOneWidget);
      expect(find.text(exercise.title), findsNothing);
      await tap(tester, 'Отмена');
      store.restore(exercise.folderId);
      await tester.pumpAndSettle();
      checkResult('11');
    },
  );

  testWidgets(
    'Calendar stays open and filters use the same local dates as comments',
    (tester) async {
      await start(tester);
      checkResult('18');
      expect(find.text('Февраль 2026'), findsNothing);
      expect(find.text('День $today'), findsNothing);
      checkCount(1);
      await tap(tester, '11 фев 2026 ▾');
      for (final (label, total, notes) in [
        ('Неделя', '32', 3),
        ('Месяц', '37', 4),
        ('Всё время', '45 / 100', 5),
        ('День', '18', 1),
      ]) {
        await tap(tester, label);
        expect(find.text('Февраль 2026'), findsOneWidget);
        checkResult(total);
        checkCount(notes);
      }
      await tap(tester, '11');
      await tap(tester, '10');
      expect(find.text('10 фев 2026 — 11 фев 2026 ▴'), findsOneWidget);
      checkResult('29');
      checkCount(2);
      await tap(tester, 'Комментарии');
      expect(find.text('День 2026-02-09'), findsNothing);
      expect(
        tester.getTopLeft(find.text('День $today')).dy,
        lessThan(tester.getTopLeft(find.text('День $yesterday')).dy),
      );
      await tap(tester, '10 фев 2026 ›');
      expect(find.text('День $today'), findsNothing);
      checkResult('11');
      checkCount(1);
      await tap(tester, 'День');
      expect(find.text('День $yesterday'), findsNothing);
      checkResult('18');
      checkCount(1);
    },
  );

  testWidgets(
    'Historical comment on a rest day can be added, edited and cleared',
    (tester) async {
      await start(tester);
      await tap(tester, '11 фев 2026 ▾');
      await tap(tester, '7');
      await tap(tester, '7');
      await tap(tester, '7 фев 2026 ▴');
      checkCount(0);
      await tap(tester, 'Комментарии');
      for (final answer in ['Отдых', 'Прогулялся', '  ']) {
        await tap(
          tester,
          answer == 'Отдых' ? 'Добавить комментарий' : 'Изменить комментарий',
        );
        await tester.enterText(find.byType(TextFormField).last, answer);
        await tap(tester, 'Сохранить');
        if (answer.trim().isEmpty) {
          expect(store.comments.containsKey('2026-02-07'), isFalse);
          checkCount(0);
        } else {
          expect(store.comments['2026-02-07'], ['', answer]);
          checkCount(1);
        }
      }
      expect(store.comments[today], ['День $today', '']);
    },
  );

  testWidgets('Past result editor exposes the full nested folder path', (
    tester,
  ) async {
    var p = store.addFolder('Книга');
    for (var i = 0; i < 5; i++) {
      p = store.addFolder('Глава $i', parentId: p.id);
    }
    store.moveFolder(exercise.folderId, p.id);
    await start(tester);
    await tap(tester, '11 фев 2026 ▾');
    await tap(tester, '10');
    await tap(tester, '10 фев 2026 ▴');
    await tap(tester, 'Изменить результаты');
    final title = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Книга'),
    );
    await tester.ensureVisible(title);
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(find.text('Путь к папке'), findsOneWidget);
    expect(find.text('Глава 2'), findsOneWidget);
  });

  testWidgets('Correcting past results skips links and preserves today', (
    tester,
  ) async {
    final linked = store.addExercise(exercise.folderId, 'Продолжение', 10, 100);
    store.setLinks(exercise.id, [linked.id]);
    await start(tester);
    await tap(tester, '11 фев 2026 ▾');
    await tap(tester, '10');
    await tap(tester, '10 фев 2026 ▴');
    for (final n in [14, 0, 9]) {
      await tap(tester, 'Изменить результаты');
      await tester.enterText(find.byType(TextFormField).first, '$n');
      await tap(tester, 'Сохранить');
      expect(exercise.history[yesterday] ?? 0, n);
      expect(exercise.history[today], 18);
      expect(exercise.total, 34 + n);
      expect(linked.history, isEmpty);
    }
    await tap(tester, 'Неделя');
    checkResult('30');
  });
}
