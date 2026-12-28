import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:field_counter/database.dart';
import 'package:field_counter/model.dart';
import 'package:drift/native.dart';

void main() {
  test('SQLite reopens after rapid taps and backup replacement', () async {
    final dir = await Directory.systemTemp.createTemp('field-test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/data.db');
    var db = FieldDatabase(NativeDatabase(file));
    final s = await db.readStore();
    final x = s.addExercise(s.addFolder('Проба').id, 'Счётчик', 1, 10);
    s.toggle(x.id);
    final writes = <Future<void>>[];
    for (int i = 0; i < 30; i++) {
      s.step(x.id, 1);
      writes.add(db.persist(s));
    }
    await Future.wait(writes);
    await db.close();
    db = FieldDatabase(NativeDatabase(file));
    final loaded = await db.readStore();
    expect(loaded.toJson(), s.toJson());
    // The old snapshot omits parentId. Nest that existing folder, then reopen.
    expect(loaded.folders.single.parentId, isNull);
    final book = loaded.addFolder('Book');
    loaded.moveFolder(x.folderId, book.id);
    await db.persist(loaded);
    await db.close();
    db = FieldDatabase(NativeDatabase(file));
    final tree = await db.readStore();
    expect(tree.folder(x.folderId).parentId, book.id);
    expect(tree.active().single.total, 30);
    expect(tree.events, hasLength(30));
    final other = Store();
    other.comments[other.today] = ['Пример', ''];
    await db.persist(other);
    expect((await db.readStore()).toJson(), other.toJson());
    await db.close();
  });
}
