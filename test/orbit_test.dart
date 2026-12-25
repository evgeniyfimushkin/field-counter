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
    'Description follows the finger before release and reverses direction',
    (tester) async {
      exercise.description = 'Пример упражнения. ' * 100;
      await start(tester, const Size(360, 780));
      final title = find.text('Описание');
      final plus = find.text('+1');
      final minus = find.byTooltip('Убавить');
      final plusAt = tester.getCenter(plus);
      final minusAt = tester.getCenter(minus);
      final initial = tester.getCenter(title);
      final finger = await tester.startGesture(initial);

      Future<double> move(double dy) async {
        await finger.moveBy(Offset(0, dy));
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getCenter(plus), plusAt);
        expect(tester.getCenter(minus), minusAt);
        return tester.getCenter(title).dy;
      }

      // Clear touch slop before comparing pointer and sheet displacement.
      await move(-30);
      final first = await move(-60);
      expect(first, lessThan(initial.dy));
      final higher = await move(-50);
      expect(first - higher, closeTo(50, 2));
      final lower = await move(40);
      expect(lower - higher, closeTo(40, 2));
      await finger.up();
      await tester.pumpAndSettle();
      expect(tester.getCenter(plus), plusAt);
      expect(tester.getCenter(minus), minusAt);
      expect(exercise.total, 24);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Tapping the sheet animates through intermediate positions in both directions',
    (tester) async {
      exercise.description = 'Пример упражнения. ' * 100;
      await start(tester, const Size(360, 780));
      final title = find.text('Описание');
      double y() => tester.getCenter(title).dy;
      Future<double> tapAndSample() async {
        await tester.tap(title);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final sample = y();
        await tester.pumpAndSettle();
        return sample;
      }

      final collapsed = y();
      final opening = await tapAndSample();
      final expanded = y();
      expect(opening, allOf(greaterThan(expanded), lessThan(collapsed)));
      final closing = await tapAndSample();
      expect(closing, allOf(greaterThan(expanded), lessThan(collapsed)));
      expect(y(), closeTo(collapsed, 1));
      await tester.pumpWidget(const SizedBox());
    },
  );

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
      final handlePosition = tester.getCenter(find.text('Описание'));
      await tester.dragFrom(const Offset(160, 400), const Offset(0, -160));
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.text('Описание')), handlePosition);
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
