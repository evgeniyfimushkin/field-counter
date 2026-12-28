import 'dart:convert';

import 'package:field_counter/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deep chain survives backup, move, trash and independent restore', () {
    final s = Store();
    const depth = 10000;
    for (int i = 0; i < depth; i++) {
      s.folders.add(
        Folder(
          id: 'node$i',
          name: 'Level',
          parentId: i == 0 ? null : 'node${i - 1}',
        ),
      );
    }
    const leaf = 'node9999';
    final x = s.addExercise(leaf, 'Count', 25, 25);
    s
      ..toggle(x.id)
      ..step(x.id, 1);
    final copy = Store.fromJson(jsonDecode(jsonEncode(s)));
    expect(copy.active().single.total, 1);
    expect(copy.subtree('node0').length, depth);
    expect(() => copy.moveFolder('node0', leaf), throwsFormatException);
    copy.trash('node20');
    expect(copy.active(), isEmpty);
    expect(copy.visible(copy.exercise(x.id)), isFalse);
    copy
      ..trash('node0')
      ..restore('node0');
    expect(copy.folderVisible(leaf), isFalse);
    copy.restore('node20');
    expect(copy.folderVisible(leaf), isTrue);
    final f = copy.addFolder('Training');
    copy.moveFolder('node20', f.id);
    expect(copy.subtree('node0'), hasLength(20));
    expect(copy.subtree(f.id), contains(leaf));
    expect(copy.exercise(x.id).total, 1);
    copy.validate();
  });
  test('reject orphaned and cyclic backups, scope names to siblings', () {
    final s = Store();
    final a = s.addFolder('A'), b = s.addFolder('B');
    final c = s.addFolder('Week', parentId: a.id);
    s.addFolder('Week', parentId: b.id);
    expect(() => s.moveFolder(c.id, b.id), throwsFormatException);
    expect(() => s.addFolder('Week', parentId: a.id), throwsFormatException);
    for (final parent in ['absent', c.id, a.id]) {
      final data = jsonDecode(jsonEncode(s));
      data['folders'][0]['parentId'] = parent;
      expect(() => Store.fromJson(data), throwsFormatException);
    }
    s.moveFolder(c.id, null);
    expect(c.parentId, isNull);
  });
}
