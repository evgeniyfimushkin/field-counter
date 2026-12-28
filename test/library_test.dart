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

  testWidgets('Move mixed selection without changing today', (tester) async {
    final s = Store();
    final a = s.addFolder('Source'), b = s.addFolder('Destination');
    final child = s.addFolder('Week', parentId: a.id);
    final exercise = s.addExercise(a.id, 'Squats', 10, 10);
    s.toggle(exercise.id);
    await start(tester, s);
    await tap(tester, 'Source');
    await tap(tester, 'Выбрать');
    await tap(tester, 'Week');
    await tap(tester, 'Squats');
    await tap(tester, 'Переместить');
    await tap(tester, 'Destination');
    await tap(tester, 'Переместить сюда');
    expect(child.parentId, b.id);
    expect(exercise.folderId, b.id);
    expect(s.active(), [exercise]);
    await tap(tester, 'Все папки');
    await tap(tester, 'Destination');
    expect(find.text('Squats'), findsOneWidget);
  });

  testWidgets('Empty trash requires explicit confirmation', (tester) async {
    final s = Store();
    final f = s.addFolder('Trash me');
    s.trash(f.id);
    await start(tester, s);
    await tap(tester, 'Корзина');
    await tap(tester, 'Очистить корзину');
    await tap(tester, 'Отмена');
    expect(s.folders, contains(f));
    await tap(tester, 'Очистить корзину');
    await tap(tester, 'Удалить навсегда');
    expect(s.folders, isEmpty);
    expect(find.text('Корзина пуста'), findsOneWidget);
  });

  testWidgets(
    'Create nested folders, navigate up and aggregate only visible exercises',
    (tester) async {
      final s = Store();
      final root = s.addFolder('Book');
      s.addFolder('Chapter');
      final x = s.addExercise(root.id, 'First', 10, 10);
      s.setCount(x.id, s.today, 20);
      await start(tester, s);
      await tap(tester, 'Book');
      for (final title in ['Chapter', 'Section']) {
        await tap(tester, 'Новая папка');
        await tester.enterText(find.byType(TextFormField), title);
        await tap(tester, 'Сохранить');
      }
      final section = s.folders.last;
      final chapter = s.folder(section.parentId!);
      expect(chapter.parentId, root.id);
      s.addExercise(section.id, 'Second', 10, 10);
      await tester.pumpAndSettle();
      await tap(tester, 'Chapter');
      await tap(tester, 'Book');
      await tap(tester, 'Все папки');
      expect(find.textContaining('50%'), findsOneWidget);
      s.trash(section.id);
      await tester.pumpAndSettle();
      expect(find.textContaining('100%'), findsOneWidget);
      s.trash(chapter.id);
      await tester.pumpAndSettle();
      await tap(tester, 'Корзина');
      expect(find.byTooltip('Восстановить'), findsOneWidget);
      await tester.tap(find.byTooltip('Восстановить'));
      await tester.pumpAndSettle();
      expect(chapter.deleted, isFalse);
      expect(section.deleted, isTrue);
      expect(find.textContaining('Section'), findsOneWidget);
    },
  );

  testWidgets('Move a subtree to another parent and back to root', (
    tester,
  ) async {
    final s = Store()..english = true;
    final first = s.addFolder('One');
    final second = s.addFolder('Two');
    final child = s.addFolder('Child', parentId: first.id);
    await start(tester, s);
    Future<void> move() async {
      await tester.tap(find.byIcon(Icons.more_horiz).first);
      await tester.pumpAndSettle();
      await tap(tester, 'Move');
    }

    await move();
    expect(find.text('One'), findsOneWidget);
    await tester.tap(find.text('Two').last);
    await tester.pumpAndSettle();
    await tap(tester, 'Move here');
    expect(first.parentId, second.id);
    expect(child.parentId, first.id);
    await tap(tester, 'Two');
    await move();
    await tap(tester, 'Move to root');
    expect(first.parentId, isNull);
    expect(child.parentId, first.id);
  });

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
  testWidgets(
    'Edit a legacy exercise with one goal and a multiline description',
    (tester) async {
      final s = Store();
      final folder = s.addFolder('Basic');
      final x = s.addExercise(folder.id, 'Press', 3, 80)..weeklyGoal = 12;
      s.setCount(x.id, s.today, 6);
      await start(tester, s);
      await tap(tester, 'Basic');
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tap(tester, 'Изменить');
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(3));
      expect(find.text('Цель'), findsOneWidget);
      expect(find.text('80'), findsOneWidget);
      await tester.enterText(fields.at(1), '50');
      final details = List.filled(30, 'Пример упражнения').join('\n\n');
      await tester.enterText(fields.last, details);
      await tester.ensureVisible(find.text('Сохранить'));
      await tap(tester, 'Сохранить');
      expect(x.totalGoal, 50);
      expect(x.goal, 50);
      expect(x.weeklyGoal, 12);
      expect(x.description, details);
      expect(find.text('6 / 50'), findsOneWidget);
    },
  );

  testWidgets('Create an exercise with a single target in English', (
    tester,
  ) async {
    final s = Store()..english = true;
    s.addFolder('Basic');
    await start(tester, s);
    await tap(tester, 'Basic');
    await tap(tester, 'New exercise');
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(3));
    expect(find.text('Goal'), findsOneWidget);
    expect(find.text('Description and examples'), findsOneWidget);
    await tester.enterText(fields.first, 'Squats');
    await tester.enterText(fields.at(1), '35');
    await tester.ensureVisible(find.text('Create'));
    await tap(tester, 'Create');
    expect(s.active(), isEmpty);
    expect(find.text("Squats"), findsOneWidget);
    expect(s.exercises.single.totalGoal, 35);
    expect(s.exercises.single.goal, 35);
    expect(s.exercises.single.weeklyGoal, isNull);
  });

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
