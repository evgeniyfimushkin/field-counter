import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'exchange.dart';
import 'model.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.store, required this.onToday});
  final Store store;
  final VoidCallback onToday;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  Store get s => widget.store;
  String t(String ru, String en) => s.english ? en : ru;
  String? folderId;
  bool bin = false;
  Color get amber => Theme.of(context).colorScheme.primary;

  void toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> edit({Folder? folder, Exercise? exercise}) async {
    final group =
        folder != null ||
        (exercise == null &&
            !s.folders.any((f) => f.id == folderId && !f.deleted));
    final original = exercise?.title ?? folder?.name;
    final name = TextEditingController(text: original);
    final desc = TextEditingController(text: exercise?.description);
    final daily = TextEditingController(
      text: (exercise?.goal ?? 10).toString(),
    );
    final overall = TextEditingController(
      text: (exercise?.totalGoal ?? 100).toString(),
    );
    final weekly = TextEditingController(
      text: exercise?.weeklyGoal?.toString(),
    );
    final form = GlobalKey<FormState>();
    final heading = group
        ? (folder == null
              ? t('Новая папка', 'New folder')
              : t('Переименовать', 'Rename'))
        : (exercise == null
              ? t('Новое упражнение', 'New exercise')
              : t('Изменить упражнение', 'Edit exercise'));
    Widget goal(TextEditingController c, String label) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: TextFormField(
        controller: c,
        decoration: InputDecoration(labelText: label),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        validator: (v) {
          if (c == weekly && v!.isEmpty) return null;
          final n = int.tryParse(v ?? '') ?? 0;
          return n > 0 && n <= 2147483647
              ? null
              : t('От 1 до 2 147 483 647', '1 to 2,147,483,647');
        },
      ),
    );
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
                    decoration: InputDecoration(
                      labelText: t('Название', 'Name'),
                    ),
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
                              (f) => f.id != folder?.id && f.name == text,
                            )
                          : s.exercises.any(
                              (x) =>
                                  x.id != exercise?.id &&
                                  x.folderId == folderId &&
                                  x.title == text,
                            );
                      return duplicate
                          ? t(
                              'Уже существует. Проверьте и корзину.',
                              'Already exists. Check trash too.',
                            )
                          : null;
                    },
                  ),
                  if (!group) ...[
                    TextFormField(
                      controller: desc,
                      decoration: InputDecoration(
                        labelText: t('Описание', 'Description'),
                      ),
                      minLines: 2,
                      maxLines: 8,
                    ),
                    goal(daily, t('Цель на день', 'Daily goal')),
                    goal(
                      weekly,
                      t('На неделю (необязательно)', 'Weekly (optional)'),
                    ),
                    goal(overall, t('Общая цель', 'Overall goal')),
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
                          ? t(
                              'Создать и добавить на сегодня',
                              'Create and add to today',
                            )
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
    if (ok == true && mounted) {
      if (group) {
        if (folder == null) {
          final created = s.addFolder(name.text);
          setState(() => folderId = created.id);
        } else {
          folder.name = name.text.trim();
          s.changed();
        }
      } else {
        final item =
            exercise ??
            s.addExercise(
              folderId!,
              name.text,
              int.parse(daily.text),
              int.parse(overall.text),
            );
        item
          ..title = name.text.trim()
          ..description = desc.text.trim()
          ..goal = int.parse(daily.text)
          ..weeklyGoal = int.tryParse(weekly.text)
          ..totalGoal = int.parse(overall.text);
        if (exercise == null) {
          s.toggle(item.id);
          widget.onToday();
        } else {
          s.changed();
        }
      }
    }
    await route.completed;
    for (final c in [name, desc, daily, weekly, overall]) {
      c.dispose();
    }
  }

  Future<void> links(Exercise x) async {
    final chosen = x.links.toSet();
    final others = s.exercises.where((e) => e != x && s.visible(e)).toList();
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => Scaffold(
            appBar: AppBar(
              title: Text(t('Связанные счётчики', 'Linked counters')),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    t(
                      'При нажатии «+» у «${x.title}» выбранные упражнения тоже получат +1.',
                      'Tapping + on “${x.title}” also increases the selected counters.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (others.isEmpty)
                    Text(
                      t(
                        'Сначала создайте ещё одно упражнение.',
                        'Create another exercise first.',
                      ),
                    ),
                  for (final e in others)
                    CheckboxListTile(
                      value: chosen.contains(e.id),
                      title: Text(e.title),
                      subtitle: Text(
                        s.canLink(x.id, e.id)
                            ? s.folder(e.folderId).name
                            : t('Связь создаст цикл', 'Would form a cycle'),
                      ),
                      onChanged: !s.canLink(x.id, e.id)
                          ? null
                          : (v) => update(() {
                              if (v == true) {
                                chosen.add(e.id);
                              } else {
                                chosen.remove(e.id);
                              }
                            }),
                    ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(t('Сохранить', 'Save')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (ok == true && mounted) s.setLinks(x.id, chosen.toList());
  }

  Future<void> remove(String id, String name, bool group) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('В корзину?', 'Move to trash?')),
        content: Text(
          '$name\n\n${group ? t('Все упражнения папки тоже попадут в корзину. ', 'All exercises in this folder will also move to trash. ') : ''}${t('История сохранится.', 'History is retained.')}',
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
    if (ok == true && mounted) s.trash(id);
  }

  Future<void> export([Folder? folder]) async {
    final progress = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                folder?.name ?? t('Вся библиотека', 'Entire library'),
              ),
              subtitle: Text(
                t(
                  'JSON без комментариев и корзины',
                  'JSON excludes comments and trash',
                ),
              ),
            ),
            for (final p in [true, false])
              ListTile(
                leading: const Icon(Icons.copy),
                title: Text(
                  p
                      ? t('С прогрессом', 'With progress')
                      : t('Без прогресса', 'Without progress'),
                ),
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    );
    if (progress == null || !mounted) return;
    try {
      final raw = exportLibrary(s, folderId: folder?.id, progress: progress);
      await Clipboard.setData(ClipboardData(text: raw));
      toast(t('Скопировано', 'Copied'));
    } on FormatException catch (e) {
      toast(e.message);
    } catch (_) {
      toast(t('Не удалось скопировать JSON', 'Could not copy JSON'));
    }
  }

  Future<void> importJson() async {
    String raw = '';
    String? error;
    bool busy = false;
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          void apply(String text) {
            try {
              final result = importLibrary(s, text);
              Navigator.pop(ctx, result);
            } on FormatException catch (e) {
              update(() => error = e.message);
            }
          }

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              18,
              18,
              18,
              MediaQuery.viewInsetsOf(ctx).bottom + 18,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t('Импорт JSON', 'Import JSON'),
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                TextField(
                  minLines: 4,
                  maxLines: 8,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (v) => raw = v,
                  decoration: InputDecoration(
                    hintText: t('Вставьте JSON', 'Paste JSON'),
                  ),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                  ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: busy ? null : () => apply(raw),
                  child: Text(t('Импортировать', 'Import')),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(t('Импортировать из файла', 'Import from file')),
                  onPressed: busy
                      ? null
                      : () async {
                          update(() {
                            busy = true;
                            error = null;
                          });
                          try {
                            final file = await FilePicker.pickFile(
                              type: FileType.custom,
                              allowedExtensions: ['json'],
                            );
                            if (file == null) return;
                            final value = utf8.decode(await file.readAsBytes());
                            if (ctx.mounted &&
                                mounted &&
                                ModalRoute.of(ctx)!.isCurrent) {
                              apply(value);
                            }
                          } catch (_) {
                            if (ctx.mounted) {
                              update(
                                () => error = t(
                                  'Не удалось прочитать файл JSON',
                                  'Could not read the JSON file',
                                ),
                              );
                            }
                          } finally {
                            if (ctx.mounted) update(() => busy = false);
                          }
                        },
                ),
              ],
            ),
          );
        },
      ),
    );
    if (message != null && mounted) toast(message);
  }

  Widget row({
    required String title,
    required String caption,
    required IconData icon,
    required VoidCallback tap,
    required VoidCallback editItem,
    required VoidCallback deleteItem,
    VoidCallback? exportItem,
    VoidCallback? linkItem,
    double? fraction,
    String? description,
  }) {
    final color = fraction == 1 ? const Color(0xffb6d79a) : amber;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xff231f1a),
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: tap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 15, 0, 15),
                  child: Row(
                    children: [
                      Icon(icon, color: amber, size: 23),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (description != null && description.isNotEmpty)
                              Text(
                                description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            const SizedBox(height: 5),
                            Text(
                              caption,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: Color(0xffd4c6b0),
                              ),
                            ),
                            if (fraction != null) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 6,
                                child: LayoutBuilder(
                                  builder: (_, c) {
                                    final n = (c.maxWidth / 8).floor().clamp(
                                      1,
                                      100,
                                    );
                                    return Row(
                                      children: [
                                        for (var i = 0; i < n; i++)
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                right: 2,
                                              ),
                                              child: ColoredBox(
                                                color: i < n * fraction
                                                    ? color
                                                    : const Color(0xff423a31),
                                                child: const SizedBox.expand(),
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            PopupMenuButton<VoidCallback>(
              icon: const Icon(Icons.more_horiz),
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: editItem,
                  child: Text(
                    linkItem == null
                        ? t('Переименовать', 'Rename')
                        : t('Изменить', 'Edit'),
                  ),
                ),
                if (linkItem != null)
                  PopupMenuItem(
                    value: linkItem,
                    child: Text(t('Связанные счётчики', 'Linked counters')),
                  ),
                if (exportItem != null)
                  PopupMenuItem(
                    value: exportItem,
                    child: Text(t('Экспорт JSON', 'Export JSON')),
                  ),
                PopupMenuItem(
                  value: deleteItem,
                  child: Text(
                    t('Удалить', 'Delete'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget folderTile(Folder f) {
    final items = s.exercises
        .where((x) => !x.deleted && x.folderId == f.id)
        .toList();
    final done = items.where((x) => x.total >= x.totalGoal).length;
    final fraction = items.isEmpty
        ? null
        : items.fold<double>(
                0,
                (n, x) => n + (x.total / x.totalGoal).clamp(0, 1),
              ) /
              items.length;
    final caption = fraction == null
        ? t('Пустая папка', 'Empty folder')
        : '${(fraction * 100).floor()}%  ·  ${t('Целей', 'Goals')} $done / ${items.length}';
    return row(
      title: f.name,
      caption: caption,
      icon: Icons.folder_outlined,
      tap: () => setState(() => folderId = f.id),
      editItem: () => edit(folder: f),
      deleteItem: () => remove(f.id, f.name, true),
      exportItem: () => export(f),
      fraction: fraction,
    );
  }

  Widget exerciseTile(Exercise x) {
    final active = s.plans[s.today]?.contains(x.id) ?? false;
    return row(
      title: x.title,
      description: x.description,
      caption:
          '${x.total} / ${x.totalGoal}${active ? t('  ·  В плане', '  ·  Planned') : ''}',
      fraction: (x.total / x.totalGoal).clamp(0, 1),
      icon: active ? Icons.check_circle_outline : Icons.add_circle_outline,
      tap: () => s.toggle(x.id),
      editItem: () => edit(exercise: x),
      deleteItem: () => remove(x.id, x.title, false),
      linkItem: () => links(x),
    );
  }

  void back() => setState(() {
    folderId = null;
    bin = false;
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (_, child) {
      final current = s.folders
          .where((f) => f.id == folderId && !f.deleted)
          .firstOrNull;
      final deleted = <String, String>{
        for (final f in s.folders.where((f) => f.deleted)) f.id: f.name,
        for (final x in s.exercises.where(
          (x) => x.deleted && !s.folder(x.folderId).deleted,
        ))
          x.id: '${x.title} · ${s.folder(x.folderId).name}',
      };
      return PopScope(
        canPop: current == null && !bin,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && (current != null || bin)) back();
        },
        child: ListView(
          key: ValueKey(bin ? 'trash' : current?.id),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          children: [
            Text(
              t('Библиотека', 'Library'),
              style: const TextStyle(
                fontFamily: 'serif',
                fontStyle: FontStyle.italic,
                fontSize: 35,
              ),
            ),
            const SizedBox(height: 8),
            if (current != null || bin)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: back,
                  icon: const Icon(Icons.chevron_left),
                  label: Text(t('Все папки', 'All folders')),
                ),
              ),
            if (bin) ...[
              Text(
                t('Корзина', 'Trash'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (deleted.isEmpty) Text(t('Корзина пуста', 'Trash is empty')),
              for (final e in deleted.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.value),
                  trailing: IconButton(
                    onPressed: () => s.restore(e.key),
                    icon: const Icon(Icons.restore),
                    tooltip: t('Восстановить', 'Restore'),
                  ),
                ),
            ] else if (current == null) ...[
              Text(
                t('Общий прогресс', 'Overall progress'),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  color: Color(0xffb6ab98),
                ),
              ),
              const SizedBox(height: 18),
              for (final f in s.folders.where((f) => !f.deleted)) folderTile(f),
              TextButton.icon(
                onPressed: () => edit(),
                icon: const Icon(Icons.add),
                label: Text(t('Новая папка', 'New folder')),
              ),
              const Divider(),
              ListTile(
                leading: Icon(Icons.input, color: amber),
                title: Text(t('Импорт JSON', 'Import JSON')),
                onTap: importJson,
              ),
              ListTile(
                leading: Icon(Icons.output, color: amber),
                title: Text(t('Экспорт JSON', 'Export JSON')),
                onTap: () => export(),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(t('Корзина', 'Trash')),
                onTap: () => setState(() => bin = true),
              ),
            ] else ...[
              Text(current.name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 14),
              for (final x in s.exercises.where(
                (x) => x.folderId == current.id && !x.deleted,
              ))
                exerciseTile(x),
              TextButton.icon(
                onPressed: () => edit(),
                icon: const Icon(Icons.add),
                label: Text(t('Новое упражнение', 'New exercise')),
              ),
              TextButton.icon(
                onPressed: () => export(current),
                icon: const Icon(Icons.output),
                label: Text(t('Экспорт JSON', 'Export JSON')),
              ),
            ],
          ],
        ),
      );
    },
  );
}
