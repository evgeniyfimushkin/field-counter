import 'dart:convert';

import 'package:field_counter/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late Store store;
  late Folder folder;
  late Exercise a, b, c, d;
  setUp(() {
    now = DateTime(2026, 1, 31, 23, 59);
    store = Store(clock: () => now);
    folder = store.addFolder('Book');
    a = store.addExercise(folder.id, 'A', 1, 2);
    b = store.addExercise(folder.id, 'B', 5, 50);
    c = store.addExercise(folder.id, 'C', 5, 50);
    d = store.addExercise(folder.id, 'D', 5, 50);
  });

  test('reset clears all dates once and protects subsequent linked counts', () {
    store
      ..toggle(b.id)
      ..setLinks(a.id, [b.id])
      ..setCount(b.id, '2026-01-15', 200)
      ..step(a.id, 1);
    store.comments[store.today] = ['Good', 'Improve'];
    b.description = 'Example';
    var calls = 0;
    store.addListener(() => calls++);
    store.resetCounter(b.id);
    expect(calls, 1);
    expect(b.history, isEmpty);
    expect(a.total, 1);
    expect(store.active(), [b]);
    expect(b.totalGoal, 50);
    expect(b.description, 'Example');
    expect(store.comments[store.today], ['Good', 'Improve']);
    final loaded = Store.fromJson(
      jsonDecode(jsonEncode(store)),
      clock: () => now,
    );
    expect(loaded.exercise(b.id).total, 0);
    loaded
      ..step(b.id, 1)
      ..step(a.id, -1);
    expect(loaded.exercise(b.id).total, 1);
    expect(loaded.exercise(a.id).total, 0);
  });

  test('a new local day starts empty but keeps history and order', () {
    store
      ..toggle(a.id)
      ..toggle(b.id)
      ..reorder(0, 1)
      ..step(a.id, 1)
      ..step(a.id, 1);
    expect(store.active(), [b, a]);
    expect(a.total, 2);
    store.toggle(a.id);
    expect(store.active(), [b]);
    store.toggle(a.id);
    expect(a.history[store.today], 2);
    now = now.add(const Duration(minutes: 2));
    expect(store.today, '2026-02-01');
    expect(store.active(), isEmpty);
    expect(store.plans['2026-01-31'], [b.id, a.id]);
    store.step(a.id, -1);
    expect(a.total, 2);
    expect(store.events.length, 2);
  });

  test('diamond counts once, rejects cycles, undoes after rule change', () {
    store
      ..setLinks(a.id, [b.id, c.id])
      ..setLinks(b.id, [d.id])
      ..setLinks(c.id, [d.id]);
    expect(() => store.setLinks(d.id, [a.id]), throwsFormatException);
    var notices = 0;
    store.addListener(() => notices++);
    store.step(a.id, 1);
    expect(notices, 1);
    expect(store.exercises.map((x) => x.total), [1, 1, 1, 1]);
    store
      ..step(d.id, 1)
      ..setLinks(a.id, [])
      ..step(a.id, -1);
    expect(store.exercises.map((x) => x.total), [0, 0, 0, 1]);
  });

  test('a removed linked rep cannot erase a later independent rep', () {
    store
      ..setLinks(a.id, [b.id])
      ..step(a.id, 1)
      ..step(b.id, -1)
      ..step(b.id, 1)
      ..step(a.id, -1);
    expect(b.total, 1);
  });

  test('manual edits do not cascade or change today', () {
    store
      ..setLinks(a.id, [b.id])
      ..step(a.id, 1)
      ..setCount(a.id, '2026-01-20', 7);
    expect(a.total, 8);
    expect(a.history[store.today], 1);
    expect(b.total, 1);
    expect(() => store.setCount(a.id, '2025-02-29', 1), throwsFormatException);
    expect(() => store.setCount(a.id, '2026-02-01', 1), throwsFormatException);
    expect(() => store.setCount(a.id, store.today, -1), throwsFormatException);
    store.setCount(a.id, '2026-01-20', 0);
    expect(a.total, 1);
  });

  test('overflow in a linked counter fails the entire operation', () {
    store
      ..setLinks(a.id, [b.id])
      ..setCount(b.id, store.today, 9007199254740991);
    expect(() => store.step(a.id, 1), throwsFormatException);
    expect(a.total, 0);
    expect(store.events.length, 1);
  });

  test('restoring folder keeps separately deleted children hidden', () {
    store
      ..toggle(a.id)
      ..toggle(b.id)
      ..step(a.id, 1)
      ..trash(b.id)
      ..trash(folder.id);
    expect(store.active(), isEmpty);
    store.restore(folder.id);
    expect(store.visible(a), isTrue);
    expect(store.visible(b), isFalse);
    expect(a.total, 1);
    expect(store.active(), isEmpty);
  });

  test('backup restores settings, order, metadata, comments, and undo', () {
    store
      ..english = true
      ..autoCheck = false
      ..toggle(a.id)
      ..setLinks(a.id, [b.id])
      ..step(a.id, 1);
    store.comments[store.today] = ['Good', 'Improve'];
    a.description = 'Описание упражнения.\n\nПример. ' * 350;
    a.extra['tags'] = ['practice'];
    folder.extra['author'] = 'A';
    b.weeklyGoal = 12;
    final copy = Store.fromJson(
      jsonDecode(jsonEncode(store)),
      clock: () => now,
    );
    expect(copy.toJson(), store.toJson());
    copy.step(a.id, -1);
    expect(copy.exercise(b.id).total, 0);
    expect(b.total, 1);
  });

  test(
    'backup refuses new versions, broken references, duplicate IDs and cycles',
    () {
      expect(
        () => Store.fromJson({...store.toJson(), 'backupVersion': 2}),
        throwsFormatException,
      );
      expect(() => Store.fromJson({}), throwsFormatException);
      store.plans[store.today] = ['missing'];
      expect(() => Store.fromJson(store.toJson()), throwsFormatException);
      store.plans.clear();
      a.links = [b.id];
      b.links = [a.id];
      expect(() => Store.fromJson(store.toJson()), throwsFormatException);
      b.links = [];
      b.id = a.id;
      expect(() => Store.fromJson(store.toJson()), throwsFormatException);
    },
  );
}
