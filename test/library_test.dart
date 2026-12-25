import 'package:field_counter/library.dart';
import 'package:field_counter/model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> start(WidgetTester tester, Store store) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: LibraryPage(store: store, onToday: () {}),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Folder progress caps each goal before averaging; selection preserves history',
    (tester) async {
      final s = Store();
      final f = s.addFolder('Basic');
      final x = s.addExercise(f.id, 'First', 5, 25);
      s.addExercise(f.id, 'Second', 10, 25);
      s.setCount(x.id, s.today, 100);
      await start(tester, s);
      expect(find.textContaining('50%'), findsOneWidget);
      await tap(tester, 'Basic');
      expect(find.text('100 / 25'), findsOneWidget);
      await tap(tester, 'First');
      expect(s.active(), [x]);
      await tap(tester, 'First');
      expect(s.active(), isEmpty);
      expect(x.total, 100);
      await tap(tester, 'Все папки');
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tap(tester, 'Удалить');
      await tap(tester, 'Удалить');
      expect(f.deleted, isTrue);
      await tap(tester, 'Корзина');
      await tester.tap(find.byTooltip('Восстановить'));
      await tester.pumpAndSettle();
      expect(f.deleted, isFalse);
      expect(x.total, 100);
    },
  );
  testWidgets('Import text adds a folder directly and leaves today empty', (
    tester,
  ) async {
    final s = Store()..english = true;
    await start(tester, s);
    await tap(tester, 'Import JSON');
    await tester.enterText(
      find.byType(TextField),
      '{"schemaVersion":1,"folder":"Basic","exercises":[{"title":"Test","defaultGoal":2}]}',
    );
    await tap(tester, 'Import');
    expect(s.folders.single.name, 'Basic');
    expect(s.exercises.single.goal, 2);
    expect(s.active(), isEmpty);
    expect(find.text('Basic'), findsOneWidget);
  });
}
