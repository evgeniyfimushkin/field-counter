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

  Future<void> hold(WidgetTester tester, String title) async {
    await tester.longPress(find.text(title));
    await tester.pumpAndSettle();
  }

  Future<void> action(WidgetTester tester, String title) async {
    await tester.tap(find.byTooltip(title));
    await tester.pumpAndSettle();
  }

  testWidgets('Reading and editing an exercise never changes the day', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = Store();
    final root = s.addFolder('База');
    final f = s.addFolder('Домашка', parentId: root.id);
    final x = s.addExercise(f.id, 'Разминка', 10, 10);
    final details = List.filled(25, 'Пример выполнения').join('\n\n');
    x.description = details;
    s.setCount(x.id, s.today, 4);
    await start(tester, s);
    await tap(tester, 'База');
    await tap(tester, 'Домашка');
    await tap(tester, 'Разминка');
    expect(find.text('База › Домашка'), findsOneWidget);
    expect(find.text('4 / 10'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    expect(find.text('Сохранить'), findsNothing);
    expect(s.active(), isEmpty);
    await tester.fling(find.byType(ListView), const Offset(0, -1500), 4000);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text(details)).dy, lessThanOrEqualTo(640));
    await tap(tester, 'Изменить');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'Приседания');
    await tester.enterText(fields.at(1), '20');
    await tester.enterText(fields.last, 'Новый пример');
    await tester.ensureVisible(find.text('Сохранить'));
    await tap(tester, 'Сохранить');
    expect(find.text('Приседания'), findsOneWidget);
    expect(find.text('4 / 20'), findsOneWidget);
    expect(find.text('Новый пример'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    await tap(tester, 'Изменить');
    await tester.enterText(fields.first, 'Отмена');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Приседания'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Домашка'), findsOneWidget);
    expect(s.active(), isEmpty);
    expect(x.total, 4);
  });

  testWidgets('Preview from caption or description keeps planned order', (
    tester,
  ) async {
    final s = Store()..english = true;
    final f = s.addFolder('Week');
    final x = s.addExercise(f.id, 'Squats', 10, 10)..description = 'Read this';
    final y = s.addExercise(f.id, 'Walk', 2, 2);
    s.toggle(y.id);
    await start(tester, s);
    await tap(tester, 'Week');
    await action(tester, 'Add to today');
    for (final label in ['Read this', '0 / 10  ·  Planned']) {
      await tap(tester, label);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(s.active(), [y, x]);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Hide from today').first);
    await tester.pumpAndSettle();
    expect(s.active(), [y]);
    expect(find.text('Edit'), findsNothing);
  });
  testWidgets('Trail includes current folder and exits on last uncheck', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = Store();
    final root = s.addFolder('База');
    final homework = s.addFolder('Домашка', parentId: root.id);
    s.addExercise(homework.id, 'Разминка', 10, 10);
    await start(tester, s);
    expect(find.text('Выбрать'), findsNothing);
    await tap(tester, 'База');
    await tap(tester, 'Домашка');
    final positions = [
      for (final title in ['Все папки', 'База', 'Домашка'])
        tester.getCenter(find.text(title)),
    ];
    expect(positions[0].dx, lessThan(positions[1].dx));
    expect(positions[1].dx, lessThan(positions[2].dx));
    expect(positions.first.dy, closeTo(positions.last.dy, 3));
    expect(positions.last.dx, lessThan(320));
    await hold(tester, 'Разминка');
    expect(find.text('Выбрано: 1'), findsOneWidget);
    await tap(tester, 'Разминка');
    expect(find.textContaining('Выбрано:'), findsNothing);
    expect(find.text('Новое упражнение'), findsOneWidget);
    expect(s.active(), isEmpty);
    await tap(tester, 'База');
    expect(find.text('Разминка'), findsNothing);
  });

  testWidgets('Confirm or cancel trash for a mixed selection', (tester) async {
    final s = Store();
    final root = s.addFolder('Base');
    final branch = s.addFolder('Week', parentId: root.id);
    final x = s.addExercise(root.id, 'Squats', 10, 10);
    final y = s.addExercise(branch.id, 'Walk', 10, 10);
    s.toggle(y.id);
    await start(tester, s);
    await tap(tester, 'Base');
    await hold(tester, 'Week');
    await action(tester, 'Другие действия');
    expect(find.text('Переименовать'), findsOneWidget);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    await tap(tester, 'Squats');
    await action(tester, 'Удалить');
    await tap(tester, 'Отмена');
    expect(find.text('Выбрано: 2'), findsOneWidget);
    expect(s.active(), [y]);
    await action(tester, 'Удалить');
    await tap(tester, 'Удалить');
    expect(s.visible(x), isFalse);
    expect(s.visible(y), isFalse);
    expect(s.active(), isEmpty);
    expect(find.textContaining('Выбрано:'), findsNothing);
  });

  testWidgets(
    'Selection actions adapt to exercise count and preserve progress',
    (tester) async {
      final s = Store()..english = true;
      final root = s.addFolder('Base');
      final x = s.addExercise(root.id, 'Squats', 10, 10);
      final y = s.addExercise(root.id, 'Walk', 10, 10);
      s.setCount(x.id, s.today, 3);
      await start(tester, s);
      await tap(tester, 'Base');
      await hold(tester, 'Squats');
      await tap(tester, 'Walk');
      await action(tester, 'More actions');
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Export JSON'), findsOneWidget);
      await tap(tester, 'Add to today');
      expect(s.active(), [x, y]);
      await hold(tester, 'Squats');
      await action(tester, 'More actions');
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Linked counters'), findsOneWidget);
      expect(find.text('Reset to zero'), findsOneWidget);
      await tap(tester, 'Hide from today');
      expect(s.active(), [y]);
      expect(x.total, 3);
    },
  );
  testWidgets('Move mixed selection without changing today', (tester) async {
    final s = Store();
    final a = s.addFolder('Source'), b = s.addFolder('Destination');
    final child = s.addFolder('Week', parentId: a.id);
    final exercise = s.addExercise(a.id, 'Squats', 10, 10);
    s.toggle(exercise.id);
    await start(tester, s);
    await tap(tester, 'Source');
    await hold(tester, 'Week');
    await tap(tester, 'Squats');
    await action(tester, 'Переместить');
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
      await tester.tap(find.byTooltip('Добавить в день').first);
      await tester.pumpAndSettle();
      expect(s.active(), [x]);
      await action(tester, 'Скрыть из дня');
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
