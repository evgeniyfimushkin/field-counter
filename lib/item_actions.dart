import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'model.dart';

Future<void> editItemDetails(
  BuildContext context,
  Store s, {
  required String? folderId,
  Folder? folder,
  bool createFolder = false,
  Exercise? exercise,
  ValueChanged<String>? onFolderCreated,
}) async {
  String t(String ru, String en) => s.english ? en : ru;
  final group = folder != null || createFolder;
  final parentId = folder == null ? folderId : folder.parentId;
  final original = exercise?.title ?? folder?.name;
  final name = TextEditingController(text: original);
  final desc = TextEditingController(text: exercise?.description);
  final goal = TextEditingController(
    text: (exercise?.totalGoal ?? 25).toString(),
  );
  final form = GlobalKey<FormState>();
  final heading = group
      ? (folder == null
            ? t('Новая папка', 'New folder')
            : t('Переименовать', 'Rename'))
      : (exercise == null
            ? t('Новое упражнение', 'New exercise')
            : t('Изменить упражнение', 'Edit exercise'));
  final route = MaterialPageRoute<bool>(
    builder: (ctx) => Scaffold(
      appBar: AppBar(title: Text(heading)),
      body: SafeArea(
        child: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: name,
                  autofocus: original == null,
                  maxLength: 80,
                  decoration: InputDecoration(labelText: t('Название', 'Name')),
                  validator: (v) {
                    final text = v!.trim();
                    if (text.isEmpty || text.runes.length > 80) {
                      return t(
                        'Введите название до 80 символов',
                        'Enter up to 80 characters',
                      );
                    }
                    final duplicate = group
                        ? s.folders.any(
                            (f) =>
                                !f.deleted &&
                                f.id != folder?.id &&
                                f.parentId == parentId &&
                                f.name == text,
                          )
                        : s.exercises.any(
                            (x) =>
                                !x.deleted &&
                                x.id != exercise?.id &&
                                x.folderId == folderId &&
                                x.title == text,
                          );
                    return duplicate
                        ? t(
                            'Это имя уже занято в этой папке.',
                            'Name already in use in this folder.',
                          )
                        : null;
                  },
                ),
                if (!group) ...[
                  TextFormField(
                    controller: goal,
                    decoration: InputDecoration(labelText: t('Цель', 'Goal')),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (v) {
                      final n = int.tryParse(v ?? '') ?? 0;
                      return n > 0 && n <= 2147483647
                          ? null
                          : t('От 1 до 2 147 483 647', '1 to 2,147,483,647');
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: desc,
                    decoration: InputDecoration(
                      labelText: t(
                        'Описание и примеры',
                        'Description and examples',
                      ),
                      alignLabelWithHint: true,
                    ),
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(fontSize: 17, height: 1.5),
                    minLines: 5,
                    maxLines: 12,
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () {
                    if (form.currentState!.validate()) {
                      Navigator.pop(ctx, true);
                    }
                  },
                  child: Text(
                    !group && exercise == null
                        ? t('Создать', 'Create')
                        : t('Сохранить', 'Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  final ok = await Navigator.push(context, route);
  if (ok == true && context.mounted) {
    if (group) {
      if (folder == null) {
        final created = s.addFolder(name.text, parentId: parentId);
        onFolderCreated?.call(created.id);
      } else {
        folder.name = name.text.trim();
        s.changed();
      }
    } else {
      final target = int.parse(goal.text);
      final item =
          exercise ?? s.addExercise(folderId!, name.text, target, target);
      item
        ..title = name.text.trim()
        ..description = desc.text.trim()
        ..goal = item.totalGoal == target ? item.goal : target
        ..totalGoal = target;
      s.changed();
    }
  }
  await route.completed;
  for (final c in [name, desc, goal]) {
    c.dispose();
  }
}

Future<bool> confirmTrash(
  BuildContext context,
  Store s,
  String name, {
  bool group = false,
}) async {
  String t(String ru, String en) => s.english ? en : ru;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('В корзину?', 'Move to trash?')),
      content: Text(
        '$name\n\n${group ? t('Вложенные папки и упражнения тоже попадут в корзину. ', 'Subfolders and exercises will also move to trash. ') : ''}${t('Результаты исчезнут из истории за все даты. Их можно вернуть из корзины.', 'Results will disappear from all dates. Restore from trash to bring them back.')}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(t('Отмена', 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(t('Удалить', 'Delete')),
        ),
      ],
    ),
  );
  return ok == true;
}

Future<bool> confirmReset(BuildContext context, Store store, Exercise x) async {
  String t(String ru, String en) => store.english ? en : ru;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('Сбросить счётчик?', 'Reset counter?')),
      content: Text(
        t(
          '«${x.title}» — ${x.total} → 0. Повторы этого упражнения за все даты будут удалены без возможности отмены. Цель и описание сохранятся.',
          '“${x.title}” — ${x.total} → 0. All repetitions of this exercise across all dates will be permanently cleared. The goal and description will stay.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(t('Отмена', 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(t('Сбросить', 'Reset')),
        ),
      ],
    ),
  );
  return ok == true;
}
