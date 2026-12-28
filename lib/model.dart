import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

/// Keys are local calendar dates. Never reinterpret them in another time zone.
String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

const _uuid = Uuid();
const _largest = 9007199254740991; // Largest losslessly portable JSON integer.

void _check(bool ok, String field) {
  if (!ok) throw FormatException('Invalid $field');
}

String _name(String input) {
  final clean = input.trim();
  _check(clean.isNotEmpty && clean.runes.length <= 80, 'name');
  return clean;
}

bool _date(String key) {
  final parsed = DateTime.tryParse('${key}T12:00:00Z');
  return parsed != null && dateKey(parsed) == key;
}

bool _goal(int n) => n > 0 && n <= 2147483647;
bool _count(int n) => n >= 0 && n <= _largest;

class Folder {
  Folder({
    required this.name,
    this.parentId,
    String? id,
    this.deleted = false,
    Map<String, dynamic>? extra,
  }) : id = id ?? _uuid.v4(),
       extra = {...?extra};
  String name, id;
  String? parentId;
  bool deleted;
  Map<String, dynamic> extra;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (parentId != null) 'parentId': parentId,
    'deleted': deleted,
    'extra': {...extra},
  };
  factory Folder.fromJson(Map<String, dynamic> json) => Folder(
    id: json['id'] as String,
    name: json['name'],
    parentId: json['parentId'] as String?,
    deleted: json['deleted'],
    extra: json['extra'],
  );
}

class Exercise {
  Exercise({
    required this.folderId,
    required this.title,
    required this.goal,
    required this.totalGoal,
    String? id,
    this.weeklyGoal,
    this.description = '',
    this.deleted = false,
    Map<String, int>? history,
    List<String>? links,
    Map<String, dynamic>? extra,
  }) : id = id ?? _uuid.v4(),
       history = {...?history},
       links = [...?links],
       extra = {...?extra};
  String id, folderId, title, description;
  bool deleted;
  int goal, totalGoal;
  int? weeklyGoal;
  Map<String, int> history;
  List<String> links;
  Map<String, dynamic> extra;

  int get total => history.values.fold(0, (a, b) => a + b);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'folderId': folderId,
    'description': description,
    'deleted': deleted,
    'goal': goal,
    'totalGoal': totalGoal,
    'weeklyGoal': weeklyGoal,
    'history': {...history},
    'links': [...links],
    'extra': {...extra},
  };

  factory Exercise.fromJson(Map<String, dynamic> json) => Exercise(
    id: json['id'] as String,
    title: json['title'],
    folderId: json['folderId'],
    description: json['description'],
    deleted: json['deleted'],
    goal: json['goal'],
    totalGoal: json['totalGoal'],
    weeklyGoal: json['weeklyGoal'],
    history: Map<String, int>.from(json['history']),
    links: List<String>.from(json['links']),
    extra: json['extra'],
  );
}

/// One entry per tap or manual edit. A tap can affect multiple counters.
class CounterEvent {
  CounterEvent(
    this.at,
    this.day,
    this.source,
    Iterable<String> targets,
    this.delta, {
    this.edit = false,
  }) : targets = List.unmodifiable(targets);
  final DateTime at;
  final String day, source;
  final List<String> targets;
  final int delta;
  final bool edit;

  Map<String, dynamic> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'day': day,
    'source': source,
    'targets': targets,
    'delta': delta,
    'edit': edit,
  };

  factory CounterEvent.fromJson(Map<String, dynamic> json) => CounterEvent(
    DateTime.parse(json['at']),
    json['day'],
    json['source'],
    List<String>.from(json['targets']),
    json['delta'],
    edit: json['edit'],
  );
}

class Store extends ChangeNotifier {
  Store({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  String get today => dateKey(_clock());
  List<Folder> folders = [];
  List<Exercise> exercises = [];
  Map<String, List<String>> comments = {}, plans = {};
  List<CounterEvent> events = [];
  bool english = false, autoCheck = true;

  Folder folder(String id) => folders.firstWhere((f) => f.id == id);
  Exercise exercise(String id) => exercises.firstWhere((x) => x.id == id);
  // Flat storage and iterative traversal keep depth independent of the call stack.
  Map<String?, List<Folder>>? _children;
  Set<String>? _visibleFolders;
  int _indexedCount = -1;
  Map<String?, List<Folder>> get _byParent {
    if (_children == null || _indexedCount != folders.length) {
      final result = <String?, List<Folder>>{};
      for (final f in folders) {
        (result[f.parentId] ??= []).add(f);
      }
      _children = result;
      _indexedCount = folders.length;
      _visibleFolders = null;
    }
    return _children!;
  }

  Set<String> _walk(String? root, {bool skipDeleted = false}) {
    final children = _byParent;
    final found = <String>{};
    final stack = <String?>[root];
    if (root != null) found.add(root);
    while (stack.isNotEmpty) {
      for (final child in children[stack.removeLast()] ?? const <Folder>[]) {
        if (skipDeleted && child.deleted) continue;
        if (found.add(child.id)) stack.add(child.id);
      }
    }
    return found;
  }

  Set<String> subtree(String id) => _walk(id);
  bool folderVisible(String id) {
    if (_indexedCount != folders.length) _visibleFolders = null;
    return (_visibleFolders ??= _walk(null, skipDeleted: true)).contains(id);
  }

  bool visible(Exercise x) => !x.deleted && folderVisible(x.folderId);
  List<Folder> folderTrail(String id) {
    final byId = {for (final f in folders) f.id: f};
    final path = <Folder>[];
    String? current = id;
    while (current != null) {
      final item = byId[current];
      if (item == null || path.length >= folders.length) {
        throw const FormatException('Invalid path');
      }
      path.add(item);
      current = item.parentId;
    }
    return path.reversed.toList();
  }

  void moveFolder(String id, String? parentId) => moveItems({id}, parentId);

  // Validate the entire selection before changing even one parent.
  void moveItems(Set<String> ids, String? parentId) {
    _check(ids.isNotEmpty, 'selection');
    if (parentId != null) {
      _check(
        folderVisible(parentId) &&
            !folderTrail(parentId).any((f) => ids.contains(f.id)),
        'parent',
      );
    }
    final groups = folders.where((f) => ids.contains(f.id)).toList();
    final items = exercises.where((x) => ids.contains(x.id)).toList();
    _check(
      groups.length + items.length == ids.length &&
          (parentId != null || items.isEmpty),
      'selection',
    );
    final names = {
      for (final f in folders)
        if (!f.deleted && f.parentId == parentId && !ids.contains(f.id)) f.name,
    };
    final titles = {
      for (final x in exercises)
        if (!x.deleted && x.folderId == parentId && !ids.contains(x.id))
          x.title,
    };
    for (final f in groups) {
      _check(folderVisible(f.id) && names.add(f.name), 'duplicate folder');
    }
    for (final x in items) {
      _check(visible(x) && titles.add(x.title), 'duplicate exercise');
    }
    for (final f in groups) {
      f.parentId = parentId;
    }
    for (final x in items) {
      x.folderId = parentId!;
    }
    changed();
  }

  List<Exercise> active() =>
      (plans[today] ?? const <String>[]).map(exercise).where(visible).toList();

  void changed() {
    _children = null;
    _visibleFolders = null;
    notifyListeners();
  }

  Folder addFolder(String name, {String? parentId}) {
    _check(parentId == null || folderVisible(parentId), "parent");
    final f = Folder(name: _name(name), parentId: parentId);
    _check(
      !folders.any(
        (other) =>
            !other.deleted &&
            other.parentId == parentId &&
            other.name == f.name,
      ),
      'duplicate folder',
    );
    folders.add(f);
    changed();
    return f;
  }

  Exercise addExercise(String folderId, String title, int goal, int totalGoal) {
    final x = Exercise(
      folderId: folderId,
      title: _name(title),
      goal: goal,
      totalGoal: totalGoal,
    );
    _check(folderVisible(folderId), 'folder');
    _check(_goal(goal) && _goal(totalGoal), 'goal');
    _check(
      !exercises.any(
        (other) =>
            !other.deleted &&
            other.folderId == folderId &&
            other.title == x.title,
      ),
      'duplicate exercise',
    );
    exercises.add(x);
    changed();
    return x;
  }

  void toggle(String id) {
    _check(visible(exercise(id)), 'exercise');
    final plan = plans.putIfAbsent(today, () => []);
    if (!plan.remove(id)) plan.add(id);
    changed();
  }

  void setPlanned(Set<String> ids, bool planned) {
    if (ids.isEmpty) return;
    _check(
      exercises.where((x) => ids.contains(x.id) && visible(x)).length ==
          ids.length,
      'selection',
    );
    final date = today;
    final plan = plans[date] ?? <String>[];
    if (planned) {
      final missing = ids.difference(plan.toSet());
      if (missing.isEmpty) return;
      plans[date] = [...plan, ...missing];
    } else {
      if (!plan.any(ids.contains)) return;
      plan.removeWhere(ids.contains);
    }
    changed();
  }

  /// Both indices refer to the displayed list. newIndex is the final position.
  void reorder(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    final items = active().map((x) => x.id).toList();
    RangeError.checkValidIndex(newIndex, items);
    items.insert(newIndex, items.removeAt(oldIndex));
    plans[today] = items;
    changed();
  }

  void trash(String id) => trashItems({id});

  void trashItems(Set<String> ids) {
    if (ids.isEmpty) return;
    final groups = folders.where((f) => ids.contains(f.id)).toList();
    final items = exercises.where((x) => ids.contains(x.id)).toList();
    _check(groups.length + items.length == ids.length, 'selection');
    // Keep individual descendant flags intact for subsequent restores.
    final branches = <String>{};
    for (final f in groups) {
      branches.addAll(subtree(f.id));
      f.deleted = true;
    }
    for (final x in items) {
      x.deleted = true;
    }
    final removed = {
      for (final x in exercises)
        if (ids.contains(x.id) || branches.contains(x.folderId)) x.id,
    };
    plans[today]?.removeWhere(removed.contains);
    changed();
  }

  String _restoredName(
    String name,
    Set<String> used,
    Map<String, dynamic> extra,
  ) {
    if (!used.contains(name)) return name;
    extra.remove('_fcSourceName');
    for (var i = 2; ; i++) {
      final suffix = ' ($i)';
      final candidate =
          String.fromCharCodes(name.runes.take(80 - suffix.length))
              .trimRight() +
          suffix;
      if (!used.contains(candidate)) return candidate;
    }
  }

  void restore(String id) {
    if (folders.any((f) => f.id == id)) {
      final item = folder(id);
      if (!item.deleted) return;
      item.name = _restoredName(item.name, {
        for (final f in folders)
          if (!f.deleted && f.parentId == item.parentId) f.name,
      }, item.extra);
      item.deleted = false;
    } else {
      final item = exercise(id);
      if (!item.deleted) return;
      item.title = _restoredName(item.title, {
        for (final x in exercises)
          if (!x.deleted && x.folderId == item.folderId) x.title,
      }, item.extra);
      item.deleted = false;
    }
    changed();
  }

  void emptyTrash() {
    final removed = {
      for (final x in exercises)
        if (!visible(x)) x.id,
    };
    final branches = {
      for (final f in folders)
        if (!folderVisible(f.id)) f.id,
    };
    if (removed.isEmpty && branches.isEmpty) return;
    folders.removeWhere((f) => branches.contains(f.id));
    exercises.removeWhere((x) => removed.contains(x.id));
    for (final x in exercises) {
      x.links.removeWhere(removed.contains);
    }
    for (final plan in plans.values) {
      plan.removeWhere(removed.contains);
    }
    // Replace the log, never mutate one held by a queued SQLite write.
    events = [
      for (final e in events)
        if (!removed.contains(e.source))
          CounterEvent(
            e.at,
            e.day,
            e.source,
            e.targets.where((key) => !removed.contains(key)),
            e.delta,
            edit: e.edit,
          ),
    ];
    changed();
  }

  /// Traverse iteratively. A diamond-shaped dependency grants a single rep.
  Set<String> _reachable(String id, {bool includeDeleted = false}) {
    final byId = {for (final x in exercises) x.id: x};
    final todo = [id], visited = <String>{};
    while (todo.isNotEmpty) {
      final key = todo.removeLast();
      final x = byId[key];
      if (x == null || (!includeDeleted && !visible(x)) || !visited.add(key)) {
        continue;
      }
      todo.addAll(x.links);
    }
    return visited;
  }

  bool canLink(String source, String target) =>
      exercises.any((x) => x.id == source) &&
      exercises.any((x) => x.id == target) &&
      !_reachable(target, includeDeleted: true).contains(source);

  void setLinks(String id, List<String> links) {
    final values = links.toSet();
    _check(values.every((target) => canLink(id, target)), 'counter links');
    exercise(id).links = values.toList();
    changed();
  }

  /// Reverse the original group even when the rules have since changed.
  /// A later manual correction is authoritative for the corrected counter.
  Set<String> _undoGroup(String source, String day) {
    final edited = <String>{};
    final debts = <String, int>{};
    var skipped = 0;
    for (final e in events.reversed) {
      if (e.day != day) continue;
      if (e.edit) {
        if (e.source == source) break;
        edited.add(e.source);
        continue;
      }
      if (e.source == source) {
        if (e.delta < 0) {
          skipped++;
        } else if (skipped > 0) {
          skipped--;
        } else {
          return e.targets
              .where(
                (key) =>
                    !edited.contains(key) &&
                    (key == source || (debts[key] ?? 0) == 0),
              )
              .toSet();
        }
      }
      // A linked result may already have been removed from its own row.
      // Do not deduct an independent repetition added after that removal.
      for (final key in e.targets) {
        final debt = (debts[key] ?? 0) - e.delta;
        debts[key] = debt < 0 ? 0 : debt;
      }
    }
    // Imported counts have no event provenance.
    return {source};
  }

  void step(String id, int delta) {
    _check(delta == 1 || delta == -1, 'step');
    final now = _clock(), x = exercise(id);
    final day = dateKey(now);
    if (!visible(x) || delta < 0 && (x.history[day] ?? 0) == 0) return;
    final targets = delta > 0 ? _reachable(id) : _undoGroup(id, day);
    if (delta < 0) {
      targets.removeWhere((key) => (exercise(key).history[day] ?? 0) == 0);
    }
    _apply(CounterEvent(now, day, id, targets, delta));
  }

  /// Use the same undo boundaries as manual edits, with a single snapshot.
  void resetCounter(String id) {
    final x = exercise(id);
    if (!visible(x) || x.history.isEmpty) return;
    final now = _clock();
    for (final entry in x.history.entries) {
      if (entry.value > 0) {
        events.add(
          CounterEvent(now, entry.key, id, [id], -entry.value, edit: true),
        );
      }
    }
    x.history.clear();
    changed();
  }

  void setCount(String id, String date, int value) {
    _check(
      _date(date) && date.compareTo(today) <= 0 && _count(value),
      'correction',
    );
    final delta = value - (exercise(id).history[date] ?? 0);
    if (delta != 0) {
      _apply(CounterEvent(_clock(), date, id, [id], delta, edit: true));
    }
  }

  void _apply(CounterEvent event) {
    final changes = <Exercise, int>{};
    for (final id in event.targets) {
      final x = exercise(id), n = event.delta;
      _check(
        _count(x.total + n) && _count((x.history[event.day] ?? 0) + n),
        'count',
      );
      changes[x] = (x.history[event.day] ?? 0) + n;
    }
    for (final entry in changes.entries) {
      if (entry.value == 0) {
        entry.key.history.remove(event.day);
      } else {
        entry.key.history[event.day] = entry.value;
      }
    }
    events.add(event);
    changed();
  }

  Map<String, dynamic> toJson({bool includeEvents = true}) => {
    'backupVersion': 1,
    'english': english,
    'autoCheck': autoCheck,
    'folders': folders.map((x) => x.toJson()).toList(),
    'exercises': exercises.map((x) => x.toJson()).toList(),
    if (includeEvents) 'events': events.map((x) => x.toJson()).toList(),
    'plans': {
      for (final e in plans.entries) e.key: [...e.value],
    },
    'comments': {
      for (final e in comments.entries) e.key: [...e.value],
    },
  };

  static Map<String, List<String>> _dates(Map data) => {
    for (final e in data.entries) e.key as String: List<String>.from(e.value),
  };

  factory Store.fromJson(
    Map<String, dynamic> json, {
    DateTime Function()? clock,
  }) {
    try {
      _check(
        json['backupVersion'] is int && json['backupVersion'] == 1,
        'backup version',
      );
      _check(
        json['folders'] is List &&
            json['exercises'] is List &&
            json['events'] is List,
        'backup collections',
      );
      final result = Store(clock: clock)
        ..english = json['english']
        ..autoCheck = json['autoCheck']
        ..folders = [for (final f in json['folders']) Folder.fromJson(f)]
        ..exercises = [for (final x in json['exercises']) Exercise.fromJson(x)]
        ..events = [for (final e in json['events']) CounterEvent.fromJson(e)]
        ..plans = _dates(json['plans'])
        ..comments = _dates(json['comments']);
      result.validate();
      return result;
    } on TypeError {
      throw const FormatException('Invalid backup fields');
    }
  }

  void validate() {
    final unique = <String>{},
        names = <(String?, String)>{},
        titles = <(String, String)>{};
    final ids = RegExp(r'^[a-zA-Z0-9._:-]{1,128}$');
    bool newId(String id) => ids.hasMatch(id) && unique.add(id);
    for (final f in folders) {
      final name = _name(f.name);
      _check(
        newId(f.id) && (f.deleted || names.add((f.parentId, name))),
        'folder',
      );
    }
    _children = null;
    _visibleFolders = null;
    _check(_walk(null).length == folders.length, 'cyclic or missing parent');
    final parents = unique.toSet(), keys = exercises.map((x) => x.id).toSet();
    final incoming = {for (final id in keys) id: 0};
    for (final x in exercises) {
      final title = _name(x.title);
      _check(
        newId(x.id) &&
            parents.contains(x.folderId) &&
            (x.deleted || titles.add((x.folderId, title))),
        'exercise',
      );
      _check(
        _goal(x.goal) &&
            _goal(x.totalGoal) &&
            (x.weeklyGoal == null || _goal(x.weeklyGoal!)),
        'goals',
      );
      _check(
        x.links.toSet().length == x.links.length && keys.containsAll(x.links),
        'links',
      );
      for (final target in x.links) {
        incoming[target] = incoming[target]! + 1;
      }
      var total = 0;
      for (final e in x.history.entries) {
        total += e.value;
        _check(_date(e.key) && _count(e.value) && _count(total), 'history');
      }
    }
    final queue = exercises.where((x) => incoming[x.id] == 0).toList();
    final byId = {for (final x in exercises) x.id: x};
    for (var i = 0; i < queue.length; i++) {
      for (final target in queue[i].links) {
        incoming[target] = incoming[target]! - 1;
        if (incoming[target] == 0) queue.add(byId[target]!);
      }
    }
    _check(queue.length == exercises.length, 'cycle');
    for (final e in comments.entries) {
      _check(_date(e.key) && e.value.length == 2, 'comments');
    }
    for (final e in plans.entries) {
      _check(
        _date(e.key) &&
            keys.containsAll(e.value) &&
            e.value.toSet().length == e.value.length,
        'plan',
      );
    }
    for (final e in events) {
      _check(
        _date(e.day) &&
            e.targets.contains(e.source) &&
            keys.containsAll(e.targets) &&
            e.targets.length == e.targets.toSet().length &&
            e.delta != 0 &&
            e.delta >= -_largest &&
            e.delta <= _largest &&
            (e.edit ? e.targets.length == 1 : e.delta.abs() == 1),
        'event',
      );
    }
  }

  void replaceWith(Store other) {
    final copy = Store.fromJson(other.toJson(), clock: _clock);
    folders = copy.folders;
    exercises = copy.exercises;
    comments = copy.comments;
    plans = copy.plans;
    english = copy.english;
    autoCheck = copy.autoCheck;
    events = copy.events;
    changed();
  }
}
