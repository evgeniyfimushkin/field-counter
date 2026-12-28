import 'dart:convert';

import 'model.dart';

typedef _Map = Map<String, dynamic>;

// Local bookkeeping never becomes an exercise property in a public export.
const _origin = '_fcSourceName';
const _envelope = '_fcEnvelope';
const _private = {
  _origin,
  '_fcLegacy',
  _envelope,
  'comments',
  'events',
  'settings',
  'plans',
  'links',
  'deleted',
  'bin',
  'backupVersion',
  'total',
  'count',
  'history',
};

_Map _extras(_Map source, Set<String> known) => {
  for (final e in source.entries)
    if (!known.contains(e.key) && !_private.contains(e.key)) e.key: e.value,
};

// A flat packet may list children before parents. Walk iteratively so depth
// never consumes the Dart stack. A removed folder cuts off its whole branch.
List<Folder> _orderedFolders(Store store, {bool skipTrash = false}) {
  final children = <String?, List<Folder>>{};
  for (final folder in store.folders) {
    if (!skipTrash || !folder.deleted) {
      (children[folder.parentId] ??= []).add(folder);
    }
  }
  final queue = [...?children[null]];
  for (var i = 0; i < queue.length; i++) {
    queue.addAll(children[queue[i].id] ?? const []);
  }
  return queue;
}

String exportLibrary(
  Store store, {
  String? folderId,
  Set<String>? selectedIds,
  required bool progress,
}) {
  final visible = _orderedFolders(store, skipTrash: true);
  final Set<String>? selection;
  String? container;
  if (selectedIds != null) {
    _require(folderId == null && selectedIds.isNotEmpty);
    final groups = visible.where((f) => selectedIds.contains(f.id)).toList();
    final items = store.exercises
        .where((x) => selectedIds.contains(x.id) && store.visible(x))
        .toList();
    _require(groups.length + items.length == selectedIds.length);
    final parents = {
      for (final f in groups) f.parentId,
      for (final x in items) x.folderId,
    };
    _require(parents.length == 1);
    // Standalone exercises need a v1 container, without its unselected siblings.
    if (items.isNotEmpty) container = parents.single;
    selection = {?container, for (final f in groups) ...store.subtree(f.id)};
  } else {
    selection = folderId == null ? null : store.subtree(folderId);
  }
  final folders = selection == null
      ? visible
      : visible.where((f) => selection!.contains(f.id)).toList();
  if (folders.isEmpty) {
    throw FormatException(
      store.english ? 'No folders to export.' : 'Нет папок для экспорта.',
    );
  }
  _Map exercise(Exercise x) => {
    ..._extras(x.extra, const {}),
    'id': x.id,
    'title': x.title,
    'defaultGoal': x.goal,
    'totalGoal': x.totalGoal,
    if (x.weeklyGoal != null) 'weeklyGoal': x.weeklyGoal,
    if (x.description.isNotEmpty) 'description': x.description,
    if (progress) 'history': x.history,
  };
  final grouped = <String, List<Exercise>>{};
  for (final x in store.exercises) {
    if (x.deleted ||
        (x.folderId == container && selectedIds?.contains(x.id) == false)) {
      continue;
    }
    (grouped[x.folderId] ??= []).add(x);
  }
  _Map folder(Folder f) => {
    ..._extras(f.extra, const {'parentId'}),
    if (f.parentId != null &&
        (selection == null || selection.contains(f.parentId)))
      'parentId': f.parentId,
    'folderId': f.id,
    'folder': f.name,
    'exercises': [
      for (final x in grouped[f.id] ?? const <Exercise>[]) exercise(x),
    ],
  };
  final root = <String, dynamic>{};
  if (folderId == null) {
    for (final f in folders) {
      final extra = f.extra[_envelope];
      if (extra is _Map) root.addAll(_extras(extra, const {}));
    }
  }
  root['schemaVersion'] = 1;
  if (folderId == null || folders.length > 1) {
    root['folders'] = folders.map(folder).toList();
  } else {
    root.addAll(folder(folders.single));
  }
  return const JsonEncoder.withIndent('  ').convert(root);
}

void _require(bool ok) {
  if (!ok) throw const FormatException('Invalid v1');
}

String _title(String value) {
  _require(value.trim().isNotEmpty && value.runes.length <= 80);
  return value.trim();
}

List<String> _tags(_Map x) =>
    x.containsKey('tags') ? List<String>.from(x['tags'] as List) : [];

_Map _book(_Map book) {
  final chapters = book['chapters'] as List;
  _require(
    chapters.isNotEmpty &&
        (!book.containsKey('author') || book['author'] is String),
  );
  final exercises = <_Map>[];
  for (final c in chapters.cast<_Map>()) {
    final chapter = _title(c['title']);
    for (final x in (c['exercises'] as List).cast<_Map>()) {
      exercises.add({
        ...x,
        'tags': {..._tags(x), chapter}.toList(),
      });
    }
  }
  return {
    ..._extras(book, {'id', 'title', 'chapters'}),
    'folder': book['title'],
    if (book.containsKey('id')) 'folderId': book['id'],
    'exercises': exercises,
  };
}

Store _decode(String raw, String today) {
  // jsonDecode normally discards duplicate keys. Its reviver visits each
  // occurrence, including escaped spellings, before returning each map.
  var duplicates = 0;
  final root = jsonDecode(
    raw.trim(),
    reviver: (key, value) {
      if (key is String) duplicates++;
      if (value is Map) duplicates -= value.length;
      if (value is double) _require(value.isFinite);
      return value;
    },
  ) as _Map;
  _require(duplicates == 0 && !root.containsKey('backupVersion'));
  _require(root['schemaVersion'] is int);
  if (root['schemaVersion'] != 1) {
    throw UnsupportedError('version');
  }
  _require(
    ['folder', 'folders', 'collection'].where(root.containsKey).length == 1,
  );
  final multi = root.containsKey('folders');
  final groups = multi
      ? (root['folders'] as List).cast<_Map>()
      : [root.containsKey('collection') ? _book(root['collection']) : root];
  _require(groups.isNotEmpty);
  final incoming = Store();
  for (final g in groups) {
    final name = _title(g['folder']);
    final folder = Folder(
      name: name,
      parentId: g['parentId'] as String?,
      id: g.containsKey('folderId') ? g['folderId'] as String : null,
      extra: {
        ..._extras(g, {
          'schemaVersion',
          'folder',
          'folderId',
          'parentId',
          'exercises',
          'folders',
          'collection',
        }),
        _origin: name,
        if (multi)
          _envelope: _extras(root, {
            'schemaVersion',
            'folders',
            'exercises',
            'folderId',
          }),
      },
    );
    incoming.folders.add(folder);
    for (final x in (g['exercises'] as List).cast<_Map>()) {
      _require(!x.containsKey('type') || x['type'] == 'counter');
      _tags(x);
      final title = _title(x['title']);
      final history = x.containsKey('history')
          ? Map<String, int>.from(x['history'] as Map)
          : <String, int>{};
      for (final k in history.keys) {
        _require(
          RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(k) &&
              !k.startsWith('0000') &&
              k.compareTo(today) <= 0,
        );
      }
      incoming.exercises.add(
        Exercise(
          folderId: folder.id,
          id: x.containsKey('id') ? x['id'] as String : null,
          title: title,
          goal: x['defaultGoal'],
          totalGoal: x.containsKey('totalGoal')
              ? x['totalGoal']
              : x['defaultGoal'],
          weeklyGoal: x.containsKey('weeklyGoal')
              ? x['weeklyGoal'] as int
              : null,
          description: x.containsKey('description')
              ? x['description'] as String
              : '',
          history: history,
          extra: {
            ..._extras(x, {
              'id',
              'title',
              'defaultGoal',
              'totalGoal',
              'weeklyGoal',
              'description',
            }),
            _origin: title,
            if (!x.containsKey('id')) '_fcLegacy': true,
          },
        ),
      );
    }
    if (!g.containsKey('folderId')) folder.extra['_fcLegacy'] = true;
  }
  incoming.validate();
  return incoming;
}

class _Report {
  int folders = 0, added = 0, days = 0, skipped = 0, conflicts = 0;
  bool trash = false;
  String describe(bool english) => english
      ? 'New folders: $folders, exercises: $added, days: $days. Skipped: $skipped, conflicts: $conflicts.${trash ? " Restore matching items from Trash." : ""}'
      : 'Новых папок: $folders, упражнений: $added, дат: $days. Пропущено: $skipped, конфликтов: $conflicts.${trash ? " Восстановите совпадения из корзины." : ""}';
}

void _merge(Store target, Store incoming, _Report report) {
  final accepted = <String>{};
  final ordered = _orderedFolders(incoming);
  _require(ordered.length == incoming.folders.length);
  final itemsByFolder = <String, List<Exercise>>{};
  for (final x in incoming.exercises) {
    (itemsByFolder[x.folderId] ??= []).add(x);
  }
  final byId = {for (final f in target.folders) f.id: f};
  final visible = _orderedFolders(
    target,
    skipTrash: true,
  ).map((f) => f.id).toSet();
  // Trash reserves stable IDs, never a visible name or a legacy binding.
  final siblings = {
    for (final f in target.folders)
      if (visible.contains(f.id)) (f.parentId, f.name): f,
  };
  for (final group in ordered) {
    final legacy = group.extra.remove('_fcLegacy') == true;
    final list = itemsByFolder[group.id] ?? const <Exercise>[];
    if (group.parentId != null && !accepted.contains(group.parentId)) {
      report.conflicts += 1 + list.length;
      continue;
    }
    final matches = legacy
        ? target.folders
              .where(
                (f) =>
                    visible.contains(f.id) &&
                    f.parentId == group.parentId &&
                    (f.name == group.name || f.extra[_origin] == group.name),
              )
              .toList()
        : [if (byId.containsKey(group.id)) byId[group.id]!];
    final folder = matches.firstOrNull ?? group;
    final duplicate = siblings[(group.parentId, group.name)];
    final trashed = matches.isNotEmpty && !visible.contains(folder.id);
    if (matches.length > 1 ||
        trashed ||
        duplicate != null && duplicate != folder ||
        target.exercises.any((x) => x.id == folder.id)) {
      report.conflicts += 1 + list.length;
      report.trash |= trashed;
      continue;
    }
    if (matches.isEmpty) {
      target.folders.add(folder);
      byId[folder.id] = folder;
      siblings[(folder.parentId, folder.name)] = folder;
      visible.add(folder.id);
      report.folders++;
    } else if (folder.name != group.name ||
        group.parentId != null && folder.parentId != group.parentId) {
      // A stable ID may have been renamed or moved locally. Keep its placement.
      report.conflicts++;
    }
    accepted.add(group.id);
    for (final item in list) {
      final noId = item.extra.remove('_fcLegacy') == true;
      final found = target.exercises
          .where(
            (x) => noId
                ? !x.deleted &&
                      x.folderId == folder.id &&
                      (x.title == item.title || x.extra[_origin] == item.title)
                : x.id == item.id,
          )
          .toList();
      final local = found.firstOrNull;
      final inTrash =
          local != null && (local.deleted || !visible.contains(local.folderId));
      if (found.length > 1 ||
          inTrash ||
          local != null && local.folderId != folder.id ||
          target.folders.any((f) => f.id == item.id) ||
          target.exercises.any(
            (x) =>
                !x.deleted &&
                x != local &&
                x.folderId == folder.id &&
                x.title == item.title,
          )) {
        report.conflicts++;
        report.trash |= inTrash;
        continue;
      }
      if (local == null) {
        item.folderId = folder.id;
        target.exercises.add(item);
        report.added++;
        report.days += item.history.length;
        continue;
      }
      final before = report.days;
      var conflict =
          local.title != item.title ||
          local.goal != item.goal ||
          local.totalGoal != item.totalGoal ||
          local.weeklyGoal != item.weeklyGoal;
      for (final e in item.history.entries) {
        if (!local.history.containsKey(e.key)) {
          local.history[e.key] = e.value;
          report.days++;
        } else if (local.history[e.key] != e.value) {
          conflict = true;
        }
      }
      if (conflict) {
        report.conflicts++;
      } else if (report.days == before) {
        report.skipped++;
      }
    }
  }
}

/// Parse and validate both the document and merged snapshot before publishing.
String importLibrary(Store store, String raw) {
  final report = _Report();
  try {
    final incoming = _decode(raw, store.today);
    final copy = Store.fromJson(store.toJson());
    _merge(copy, incoming, report);
    copy.validate();
    if (report.folders + report.added + report.days > 0) {
      store.replaceWith(copy);
    }
    return report.describe(store.english);
  } on UnsupportedError {
    throw FormatException(
      store.english
          ? 'Unknown version. Update Field Counter.'
          : 'Неизвестная версия формата. Обновите Field Counter.',
    );
  } on Object catch (e) {
    if (e is! FormatException && e is! TypeError && e is! StackOverflowError) {
      rethrow;
    }
    throw FormatException(
      store.english
          ? 'Invalid library JSON. Check names, IDs, goals and dates.'
          : 'Некорректный JSON библиотеки. Проверьте имена, ID, цели и даты.',
    );
  }
}
