import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:field_counter/database.dart';
import 'package:field_counter/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'batch moves are atomic and retain plans, links, history and nested paths',
    () {
      final s = Store();
      final a = s.addFolder('A'), b = s.addFolder('B');
      final c = s.addFolder('C', parentId: a.id);
      final x = s.addExercise(a.id, 'Press', 10, 10);
      final y = s.addExercise(c.id, 'Push', 5, 5);
      s
        ..toggle(x.id)
        ..setLinks(x.id, [y.id])
        ..step(x.id, 1);
      final ids = {c.id, x.id};
      final duplicate = s.addExercise(b.id, 'Press', 5, 5);
      for (final dest in [null, b.id, c.id]) {
        expect(() => s.moveItems(ids, dest), throwsFormatException);
        expect(c.parentId, a.id);
        expect(x.folderId, a.id);
      }
      s.trash(duplicate.id);
      s.moveItems(ids, b.id);
      expect(s.folderTrail(y.folderId).map((f) => f.name), ['B', 'C']);
      expect(s.active().single.total, 1);
      expect(x.folderId, b.id);
      s.restore(duplicate.id);
      expect(duplicate.title, 'Press (2)');
      s.step(x.id, -1);
      expect(y.total, 0);
      s.validate();
    },
  );
  test('trash frees names immediately and collisions restore with suffix', () {
    final s = Store();
    final name = 'a' * 80;
    final f = s.addFolder(name);
    final x = s.addExercise(f.id, name, 1, 1);
    s
      ..step(x.id, 1)
      ..trash(x.id);
    s.addExercise(f.id, name, 1, 1);
    s.trash(f.id);
    s.addFolder(name);
    final restored = Store.fromJson(jsonDecode(jsonEncode(s)));
    restored
      ..restore(f.id)
      ..restore(x.id);
    expect(restored.folder(f.id).name, endsWith(' (2)'));
    expect(restored.exercise(x.id).title, endsWith(' (2)'));
    expect(restored.exercise(x.id).total, 1);
    restored.validate();
  });
  test(
    'purge removes nested trash from pending writes, log and links',
    () async {
      final dir = await Directory.systemTemp.createTemp('fc-bin-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/data.db');
      var db = FieldDatabase(NativeDatabase(file));
      final s = await db.readStore();
      final f = s.addFolder('Active'), branch = s.addFolder('Bin');
      final nested = s.addFolder('Nested', parentId: branch.id);
      final x = s.addExercise(f.id, 'Keep', 1, 1);
      final y = s.addExercise(nested.id, 'Remove', 1, 1);
      final z = s.addExercise(f.id, 'Gone', 1, 1);
      s
        ..setLinks(x.id, [y.id, z.id])
        ..toggle(x.id)
        ..step(x.id, 1)
        ..step(y.id, 1);
      s.comments[s.today] = ['Good', 'Improve'];
      s.plans['2020-01-01'] = [x.id, y.id, z.id];
      await db.persist(s);
      s
        ..trash(branch.id)
        ..trash(z.id);
      final pending = db.persist(s);
      s.emptyTrash();
      await Future.wait([pending, db.persist(s)]);
      await db.close();
      db = FieldDatabase(NativeDatabase(file));
      final loaded = await db.readStore();
      expect(loaded.events.single.targets, [x.id]);
      expect(loaded.plans['2020-01-01'], [x.id]);
      expect(loaded.active().single.links, isEmpty);
      expect(loaded.exercises.single.total, 1);
      expect(loaded.folders.single.name, 'Active');
      expect(loaded.comments, s.comments);
      loaded.step(x.id, -1);
      expect(loaded.active().single.total, 0);
      await db.close();
    },
  );
}
