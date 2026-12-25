import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'model.dart';

class FieldDatabase extends GeneratedDatabase {
  FieldDatabase(super.executor);
  static Future<FieldDatabase> open() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return FieldDatabase(
      NativeDatabase.createInBackground(
        File(path.join(dir.path, 'field-counter.db')),
      ),
    );
  }

  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement(
        'CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), body TEXT NOT NULL)',
      );
      await customStatement(
        'CREATE TABLE events (seq INTEGER PRIMARY KEY, body TEXT NOT NULL)',
      );
    },
    onUpgrade: (m, from, to) async =>
        throw StateError('Unsupported database migration $from → $to'),
  );
  Future<Store> readStore() async {
    final row = await customSelect('SELECT body FROM state WHERE id=1')
        .getSingleOrNull();
    if (row == null) return Store();
    final data = jsonDecode(row.read<String>('body')) as Map<String, dynamic>;
    final log = await customSelect('SELECT body FROM events ORDER BY seq')
        .get();
    data['events'] = [
      for (final entry in log) jsonDecode(entry.read<String>('body')),
    ];
    final store = Store.fromJson(data);
    _saved = store.events.length;
    _last = store.events.lastOrNull;
    return store;
  }

  int _saved = 0;
  CounterEvent? _last;
  // Serialize writes so that a late response never overwrites newer edits.
  Future<void> _queue = Future.value();
  Future<void> persist(Store store) {
    final body = jsonEncode(store.toJson(includeEvents: false));
    final events = store.events;
    final length = events.length;
    final op = _queue.then((_) async {
      final replaced =
          length < _saved ||
          (_saved > 0 && !identical(events[_saved - 1], _last));
      await transaction(() async {
        await customStatement(
          'INSERT OR REPLACE INTO state(id,body) VALUES(1,?)',
          [body],
        );
        if (replaced) await customStatement('DELETE FROM events');
        for (int i = replaced ? 0 : _saved; i < length; i++) {
          await customStatement('INSERT INTO events(seq,body) VALUES(?,?)', [
            i,
            jsonEncode(events[i].toJson()),
          ]);
        }
      });
      _saved = length;
      _last = length == 0 ? null : events[length - 1];
    });
    _queue = op.catchError((Object _) {});
    return op;
  }
}
