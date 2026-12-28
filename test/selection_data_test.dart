import 'package:field_counter/exchange.dart';
import 'package:field_counter/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Plan selection updates once, preserving existing order and history',
    () {
      final s = Store();
      final root = s.addFolder('Base');
      final x = s.addExercise(root.id, 'X', 1, 1);
      final y = s.addExercise(root.id, 'Y', 1, 1);
      final z = s.addExercise(root.id, 'Z', 1, 1);
      s
        ..toggle(y.id)
        ..step(y.id, 1);
      var saves = 0;
      s.addListener(() => saves++);
      s
        ..setPlanned({z.id, y.id, x.id}, true)
        ..setPlanned({x.id, y.id}, true);
      expect(s.active(), [y, z, x]);
      expect(saves, 1);
      expect(() => s.setPlanned({y.id, root.id}, false), throwsFormatException);
      expect(s.active(), [y, z, x]);
      s.setPlanned({x.id, y.id}, false);
      expect(s.active(), [z]);
      expect(y.total, 1);
      expect(saves, 2);
      s.validate();
    },
  );
  test('Mixed trash removes all affected plan entries in one change', () {
    final s = Store();
    final root = s.addFolder('Base');
    final branch = s.addFolder('Week', parentId: root.id);
    final child = s.addFolder('Day', parentId: branch.id);
    final x = s.addExercise(root.id, 'X', 5, 5);
    final y = s.addExercise(child.id, 'Y', 5, 5);
    final z = s.addExercise(root.id, 'Z', 5, 5);
    s
      ..setPlanned({x.id, y.id, z.id}, true)
      ..step(y.id, 1);
    var saves = 0;
    s.addListener(() => saves++);
    expect(() => s.trashItems({branch.id, 'unknown'}), throwsFormatException);
    expect(s.active(), [x, y, z]);
    s.trashItems({x.id, branch.id});
    expect(saves, 1);
    expect(s.plans[s.today], [z.id]);
    expect(s.visible(y), false);
    expect(y.deleted, false);
    s.restore(branch.id);
    expect(s.visible(y), true);
    expect(s.visible(x), false);
    expect(y.total, 1);
    s.validate();
  });
  test(
    'Export selection includes branches and only explicitly selected siblings',
    () {
      final s = Store();
      final root = s.addFolder('Base');
      final parent = s.addFolder('Week', parentId: root.id);
      final branch = s.addFolder('Day', parentId: parent.id);
      final child = s.addFolder('Evening', parentId: branch.id);
      final other = s.addFolder('Other', parentId: parent.id);
      final x = s.addExercise(parent.id, 'X', 5, 5);
      final y = s.addExercise(child.id, 'Y', 5, 5);
      final deleted = s.addExercise(branch.id, 'Deleted', 5, 5);
      s
        ..addExercise(parent.id, 'Unselected', 5, 5)
        ..trash(deleted.id)
        ..step(x.id, 1)
        ..step(y.id, 1);
      Store copy(Set<String> ids, {bool progress = false}) {
        final result = Store();
        importLibrary(
          result,
          exportLibrary(s, selectedIds: ids, progress: progress),
        );
        result.validate();
        return result;
      }

      for (final p in [true, false]) {
        final result = copy({branch.id, x.id}, progress: p);
        expect(result.folders.map((f) => f.id), [
          parent.id,
          branch.id,
          child.id,
        ]);
        expect(result.folder(parent.id).parentId, isNull);
        expect(result.folder(branch.id).parentId, parent.id);
        expect(
          result.exercises.map((x) => x.id),
          unorderedEquals([x.id, y.id]),
        );
        expect(result.exercises.map((x) => x.total), everyElement(p ? 1 : 0));
      }
      final branches = copy({branch.id, other.id});
      expect(branches.folder(branch.id).parentId, isNull);
      expect(branches.folder(other.id).parentId, isNull);
      expect(branches.folder(child.id).parentId, branch.id);
      expect(branches.exercises.single.id, y.id);
      expect(copy({x.id}).exercises.single.id, x.id);
      expect(() => copy({}), throwsFormatException);
      expect(() => copy({x.id, deleted.id}), throwsFormatException);
      expect(() => copy({x.id, y.id}), throwsFormatException);
      expect(parent.parentId, root.id);
    },
  );
}
