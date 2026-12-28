import 'dart:convert';
import 'dart:io';

import 'package:field_counter/exchange.dart';
import 'package:field_counter/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Store create() => Store(clock: () => DateTime(2026, 1, 15));
  String fixture(String name) =>
      File('examples/field-counter-$name.json').readAsStringSync();
  String pack(String value) =>
      '{"schemaVersion":1,"folder":"A","exercises":[$value]}';
  const exercise = '{"title":"X","defaultGoal":3}';

  test('long description and legacy goals survive both v1 export modes', () {
    final text = List.filled(500, 'Упражнение и пример.').join('\n\n');
    final src = create();
    importLibrary(
      src,
      pack(
        jsonEncode({
          'title': 'A',
          'defaultGoal': 2,
          'totalGoal': 25,
          'weeklyGoal': 10,
          'description': text,
          'history': {'2026-01-10': 15},
        }),
      ),
    );
    for (final progress in [false, true]) {
      final dst = create();
      importLibrary(dst, exportLibrary(src, progress: progress));
      final x = dst.exercises.single;
      expect(x.description, text);
      expect(x.totalGoal, 25);
      expect(x.total, progress ? 15 : 0);
      expect(x.weeklyGoal, 10);
    }
  });
  for (final name in ['example', 'library', 'pack', 'progress', 'tree']) {
    test('v1 fixture $name round trips and imports only once', () {
      final s = create();
      final raw = fixture(name);
      importLibrary(s, raw);
      expect(s.active(), isEmpty);
      final output = exportLibrary(s, progress: true);
      importLibrary(s, raw);
      expect(exportLibrary(s, progress: true), output);
      final dest = create();
      importLibrary(dest, output);
      expect(exportLibrary(dest, progress: true), output);
    });
  }
  test('branch export detaches the root and skips trash at every depth', () {
    final src = create();
    importLibrary(src, fixture('tree'));
    src.step('warmup.squats', 1);
    final sibling = src.addFolder('Разминка', parentId: 'training');
    final hidden = src.addFolder('Hidden', parentId: 'week-1');
    src.addFolder('Hidden child', parentId: hidden.id);
    src.trash(hidden.id);
    final full = create();
    importLibrary(full, exportLibrary(src, progress: true));
    expect(full.folders, hasLength(4));
    expect(full.folder(sibling.id).parentId, 'training');
    for (final progress in [false, true]) {
      final raw = exportLibrary(src, folderId: 'week-1', progress: progress);
      final dst = create();
      importLibrary(dst, raw);
      expect(dst.folders, hasLength(2));
      expect(dst.folder('week-1').parentId, isNull);
      expect(dst.folder('warmup').parentId, 'week-1');
      expect(dst.exercises.single.total, progress ? 1 : 0);
      importLibrary(src, raw);
      expect(src.folder('week-1').parentId, 'training');
    }
    final leaf = jsonDecode(
      exportLibrary(src, folderId: 'warmup', progress: true),
    );
    expect(leaf['folderId'], 'warmup');
    expect(leaf.containsKey('parentId'), isFalse);
    src.trash('training');
    expect(
      () => exportLibrary(src, folderId: 'warmup', progress: true),
      throwsFormatException,
    );
  });

  test('conflict at a parent does not attach descendants elsewhere', () {
    final s = create();
    s.addFolder('Тренировка');
    expect(importLibrary(s, fixture('tree')), contains('конфликтов: 4'));
    expect(s.folders, hasLength(1));
    expect(s.exercises, isEmpty);
  });

  test('parent references may follow children in deeply nested documents', () {
    const depth = 1200;
    final raw = jsonEncode({
      'schemaVersion': 1,
      'folders': [
        for (int i = depth; i >= 0; i--)
          {
            'folder': 'Level',
            'folderId': 'id$i',
            if (i > 0) 'parentId': 'id${i - 1}',
            'exercises': [],
          },
      ],
    });
    final s = create();
    importLibrary(s, raw);
    expect(s.folders, hasLength(depth + 1));
    expect(s.folder('id1200').parentId, 'id1199');
    final dst = create();
    importLibrary(dst, exportLibrary(s, progress: false));
    expect(dst.folder('id1200').parentId, 'id1199');
  });

  test('invalid ancestry always rejects the entire document', () {
    final s = create()..addFolder('Local');
    final before = jsonEncode(s);
    for (final parent in ['absent', 'a', 'b']) {
      final raw = jsonEncode({
        'schemaVersion': 1,
        'folders': [
          {'folder': 'A', 'folderId': 'a', 'parentId': parent, 'exercises': []},
          {'folder': 'B', 'folderId': 'b', 'parentId': 'a', 'exercises': []},
        ],
      });
      expect(() => importLibrary(s, raw), throwsFormatException);
      expect(jsonEncode(s), before);
    }
  });

  test('legacy name bindings survive local edits and backup restore', () {
    final s = create();
    importLibrary(s, pack(exercise));
    expect(s.exercises.single.totalGoal, 3);
    s.folders.single.name = 'New';
    s.exercises.single.title = 'Changed';
    final dest = Store.fromJson(s.toJson());
    importLibrary(dest, pack(exercise));
    expect(dest.exercises.single.title, 'Changed');
    expect(dest.folders.single.name, 'New');
  });
  test('collection retains author, tags, chapter and optional metadata', () {
    final s = create();
    importLibrary(s, '''{"schemaVersion":1,"collection":{"id":"a","title":"Book","author":"A","chapters":[
      {"title":"First","exercises":[{"title":"X","tags":["tag"],"defaultGoal":5,"difficulty":2}]},
      {"title":"Second","exercises":[{"title":"Y","defaultGoal":4}]}
    ]}}''');
    final out = jsonDecode(exportLibrary(s, folderId: 'a', progress: false));
    expect(out['author'], 'A');
    expect(out['exercises'][0]['tags'], ['tag', 'First']);
    expect(out['exercises'][0]['difficulty'], 2);
    expect(out['exercises'][1]['tags'], ['Second']);
  });
  test('merge only absent dates, preserve local goals and linked counts', () {
    final s = create();
    final f = s.addFolder('A');
    final x = s.addExercise(f.id, 'X', 3, 10);
    final y = s.addExercise(f.id, 'Y', 3, 10);
    s.setLinks(x.id, [y.id]);
    s.setCount(x.id, '2026-01-10', 28);
    final raw = pack(
      '{"title":"X","defaultGoal":6,"history":{"2026-01-10":29,"2026-01-11":10}}',
    );
    expect(importLibrary(s, raw), contains('конфликтов: 1'));
    expect(s.exercise(x.id).total, 38);
    expect(s.exercise(y.id).total, 0);
    expect(s.exercise(x.id).goal, 3);
    importLibrary(s, raw);
    expect(s.exercise(x.id).total, 38);
  });
  test('conflicting IDs and deleted entries do not silently merge', () {
    final s = create();
    importLibrary(s, pack(exercise));
    final conflict = pack(
      '{"title":"X","defaultGoal":3,"id":"another","history":{"2026-01-12":2}}',
    );
    expect(importLibrary(s, conflict), contains('конфликтов: 1'));
    expect(s.exercises.single.total, 0);
    final withIds = exportLibrary(s, progress: true);
    s.trash(s.exercises.single.id);
    expect(importLibrary(s, withIds), contains('корзины'));
    expect(s.exercises.single.deleted, isTrue);
  });
  test('trashed exercise names are free but stable IDs remain reserved', () {
    final s = create();
    importLibrary(s, pack(exercise));
    final old = s.exercises.single.id;
    s.step(old, 1);
    s.trash(old);
    final replacement = pack('{"title":"X","defaultGoal":3,"id":"new"}');
    expect(importLibrary(s, replacement), contains('конфликтов: 0'));
    expect(s.exercise(old).deleted, isTrue);
    expect(s.exercise(old).total, 1);
    expect(s.exercise('new').total, 0);
    expect(importLibrary(s, replacement), contains('конфликтов: 0'));
    expect(s.exercises, hasLength(2));
  });

  test('folder under trash allows a new tree, but never resurrects by ID', () {
    final s = create();
    final tree = fixture('tree');
    importLibrary(s, tree);
    s.trash('training');
    expect(importLibrary(s, tree), contains('корзины'));
    final replacement = tree
        .replaceAll('training', 'new-training')
        .replaceAll('week-1', 'new-week')
        .replaceAll('warmup', 'new-warmup');
    expect(importLibrary(s, replacement), contains('конфликтов: 0'));
    expect(s.folderVisible('warmup'), isFalse);
    expect(s.folderVisible('new-warmup'), isTrue);
    expect(s.folders, hasLength(6));
    expect(s.exercises, hasLength(2));
    expect(importLibrary(s, replacement), contains('конфликтов: 0'));
  });

  for (final trashFolder in [false, true]) {
    test(
      'legacy import ignores trash before and after restoring an occupied name (folder: $trashFolder)',
      () {
        final s = create();
        final raw = pack(exercise);
        importLibrary(s, raw);
        final old = s.exercises.single.id;
        final removed = trashFolder ? s.folders.single.id : old;
        s.step(old, 1);
        s.trash(removed);
        expect(importLibrary(s, raw), contains('конфликтов: 0'));
        expect(s.visible(s.exercise(old)), isFalse);
        final replacement = s.exercises.singleWhere(s.visible);
        expect(replacement.total, 0);
        s.restore(removed);
        final extraDay = pack(
          '{"title":"X","defaultGoal":3,"history":{"2026-01-14":2}}',
        );
        expect(importLibrary(s, extraDay), contains('конфликтов: 0'));
        expect(s.exercise(old).total, 1);
        expect(s.exercise(replacement.id).total, 2);
        expect(s.exercises, hasLength(2));
      },
    );
  }

  test('export excludes private information, trashed counters and optional history', () {
    final s = create();
    final f = s.addFolder('A');
    final x = s.addExercise(f.id, 'X', 3, 10);
    s.step(x.id, 1);
    s.comments[s.today] = ['private', 'memo'];
    s.trash(s.addExercise(f.id, 'Hidden', 3, 10).id);
    final raw = exportLibrary(s, folderId: f.id, progress: false);
    for (final key in ['private', 'Hidden', 'history', 'events', 'comments']) {
      expect(raw, isNot(contains(key)));
    }
    importLibrary(s, raw);
    expect(s.exercise(x.id).total, 1);
  });
  test('invalid documents leave all data intact', () {
    final s = create();
    s.addFolder('existing');
    final before = jsonEncode(s);
    for (final bad in [
      '{"schemaVersion":2,"folders":[]}',
      pack('$exercise,$exercise'),
      pack('{"title":"X","defaultGoal":1,"defaultGoal":2}'),
      pack('{"title":"X","type":"unknown","defaultGoal":1}'),
      pack('{"title":"X","defaultGoal":0}'),
      pack('{"title":"X","defaultGoal":3,"history":{"2026-01-16":1}}'),
      pack(
        '{"title":"X","defaultGoal":3,"history":{"2026-01-01":9007199254740991,"2026-01-02":1}}',
      ),
      '{"schemaVersion":1,"folders":[{"folder":"valid","exercises":[]},{"folder":"bad","exercises":[{"title":"x","defaultGoal":5,"history":{"2024-02-30":1}}]}]}',
      '{"schemaVersion":1,"folder":"A","exercises":[null]}',
      jsonEncode(s),
    ]) {
      expect(() => importLibrary(s, bad), throwsFormatException, reason: bad);
      expect(jsonEncode(s), before);
    }
  });
}
