import 'package:field_counter/model.dart';
import 'package:field_counter/orbit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Store store;
  late Exercise exercise;
  setUp(() {
    store = Store(clock: () => DateTime(2026, 12, 24));
    exercise = store.addExercise(
      store.addFolder('Training').id,
      'Squats',
      10,
      25,
    );
    store.setCount(exercise.id, '2026-12-23', 24);
    store.toggle(exercise.id);
  });
  Future<void> start(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: OrbitPage(store: store, exercise: exercise),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Orbit uses cumulative progress and keeps controls while reading',
    (tester) async {
      exercise.description = 'Один повтор.\n\n' * 90;
      await start(tester, const Size(360, 780));
      expect(find.text('24'), findsOneWidget);
      expect(find.text('из 25'), findsOneWidget);
      await tester.tap(find.byTooltip('Убавить'));
      await tester.pumpAndSettle();
      expect(exercise.total, 24);
      final position = tester.getCenter(find.text('+1'));
      await tester.drag(find.text('Описание'), const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsOneWidget);
      await tester.dragFrom(const Offset(160, 400), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+1'));
      await tester.tap(find.text('+1'));
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.text('+1')), position);
      expect(find.text('26 / 25'), findsOneWidget);
      expect(find.text('Сегодня +2'), findsOneWidget);
      await tester.tap(find.text('Описание'));
      await tester.pumpAndSettle();
      expect(find.text('26'), findsOneWidget);
      await tester.tap(find.byTooltip('Убавить'));
      await tester.pumpAndSettle();
      expect(exercise.total, 25);
      expect(exercise.history[store.today], 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'English editor preserves examples across save and cancel on a small display',
    (tester) async {
      store.english = true;
      await start(tester, const Size(320, 568));
      await tester.tap(find.text('Add description'));
      await tester.pumpAndSettle();
      final long = 'Practice\n\nExample\n' * 350;
      await tester.enterText(find.byType(TextField), long);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(exercise.description, long.trim());
      await tester.tap(find.byTooltip('Edit description'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Changed');
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(exercise.description, long.trim());
      await tester.drag(find.text('Description'), const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
