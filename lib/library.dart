import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'exchange.dart';
import 'item_actions.dart';
import 'model.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.store,
    required this.onToday,
    this.active = true,
  });
  final bool active;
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

  Future<void> edit({
    Folder? folder,
    Exercise? exercise,
    bool createFolder = false,
  }) => editItemDetails(
    context,
    s,
    folderId:
        folderId != null &&
            s.folders.any((f) => f.id == folderId && s.folderVisible(f.id))
        ? folderId
        : null,
    createFolder: createFolder,
    folder: folder,
    exercise: exercise,
    onFolderCreated: (id) => setState(() => folderId = id),
    onAdded: widget.onToday,
  );

  String folderPath(String id) {
    final byId = {for (final f in s.folders) f.id: f};
    final parts = <String>[];
    Folder? item = byId[id];
    while (item != null) {
      parts.add(item.name);
      item = byId[item.parentId];
    }
    return parts.reversed.join(' › ');
  }

  Future<void> moveFolder(Folder folder) async {
    String? destination;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .72,
          child: StatefulBuilder(
            builder: (ctx, update) {
              final current = destination == null
                  ? null
                  : s.folder(destination!);
              final children = s.folders
                  .where(
                    (f) =>
                        !f.deleted &&
                        f.id != folder.id &&
                        f.parentId == destination,
                  )
                  .toList();
              final conflict = s.folders.any(
                (f) =>
                    f.id != folder.id &&
                    f.parentId == destination &&
                    f.name == folder.name,
              );
              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t(
                        'Переместить «${folder.name}»',
                        'Move “${folder.name}”',
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    if (current == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(t('Все папки', 'All folders')),
                      )
                    else
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.arrow_upward),
                        title: Text(
                          folderPath(current.id),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () =>
                            update(() => destination = current.parentId),
                      ),
                    const Divider(),
                    Expanded(
                      child: ListView.builder(
                        key: ValueKey(destination),
                        itemCount: children.length,
                        itemBuilder: (_, index) {
                          final f = children[index];
                          return ListTile(
                            leading: const Icon(Icons.folder_outlined),
                            title: Text(f.name),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => update(() => destination = f.id),
                          );
                        },
                      ),
                    ),
                    if (conflict)
                      Text(
                        t(
                          'Папка с таким именем уже есть. Проверьте и корзину.',
                          'Folder name already in use. Check trash too.',
                        ),
                      ),
                    FilledButton(
                      onPressed: destination == folder.parentId || conflict
                          ? null
                          : () => Navigator.pop(ctx, true),
                      child: Text(
                        current == null
                            ? t('В корень библиотеки', 'Move to root')
                            : t('Переместить сюда', 'Move here'),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      s.moveFolder(folder.id, destination);
      toast(t('Папка перемещена', 'Folder moved'));
    } on FormatException {
      toast(t('Не удалось переместить папку', 'Could not move folder'));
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
                            ? folderPath(e.folderId)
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
    if (await confirmTrash(context, s, name, group: group) && mounted) {
      s.trash(id);
    }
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
    VoidCallback? moveItem,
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
                if (moveItem != null)
                  PopupMenuItem(
                    value: moveItem,
                    child: Text(t('Переместить', 'Move')),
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

  Widget folderTile(
    Folder f,
    Map<String?, List<Folder>> children,
    Map<String, List<Exercise>> byFolder,
  ) {
    // At a given level, subtrees are disjoint. Visit each active node once.
    final pending = [f];
    final items = <Exercise>[];
    while (pending.isNotEmpty) {
      final id = pending.removeLast().id;
      pending.addAll(children[id] ?? const []);
      items.addAll(byFolder[id] ?? const []);
    }
    final done = items.where((x) => x.total >= x.totalGoal).length;
    final fraction = items.isEmpty
        ? null
        : items.fold<double>(
                0,
                (n, x) => n + (x.total / x.totalGoal).clamp(0, 1),
              ) /
              items.length;
    final caption = fraction == null
        ? children.containsKey(f.id)
              ? t('Нет упражнений', 'No exercises')
              : t('Пустая папка', 'Empty folder')
        : '${(fraction * 100).floor()}%  ·  ${t('Целей', 'Goals')} $done / ${items.length}';
    return row(
      title: f.name,
      caption: caption,
      icon: Icons.folder_outlined,
      tap: () => setState(() => folderId = f.id),
      editItem: () => edit(folder: f),
      moveItem: () => moveFolder(f),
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

  void back(Folder? current) => setState(() {
    folderId = current?.parentId;
    bin = false;
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (_, child) {
      final current = s.folders
          .where((f) => f.id == folderId && s.folderVisible(f.id))
          .firstOrNull;
      final children = <String?, List<Folder>>{};
      final byFolder = <String, List<Exercise>>{};
      for (final f in s.folders) {
        if (!f.deleted) (children[f.parentId] ??= []).add(f);
      }
      for (final x in s.exercises) {
        if (!x.deleted) (byFolder[x.folderId] ??= []).add(x);
      }
      final deleted = <String, String>{
        if (bin) ...{
          for (final f in s.folders.where(
            (f) =>
                f.deleted &&
                (f.parentId == null || s.folderVisible(f.parentId!)),
          ))
            f.id: folderPath(f.id),
          for (final x in s.exercises.where(
            (x) => x.deleted && s.folderVisible(x.folderId),
          ))
            x.id: '${x.title} · ${folderPath(x.folderId)}',
        },
      };
      return PopScope(
        canPop: !widget.active || current == null && !bin,
        onPopInvokedWithResult: (didPop, _) {
          if (widget.active && !didPop && (current != null || bin)) {
            back(current);
          }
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
              Row(
                children: [
                  if (current?.parentId != null)
                    IconButton(
                      onPressed: () => back(null),
                      tooltip: t('Все папки', 'All folders'),
                      icon: const Icon(Icons.home_outlined),
                    ),
                  Flexible(
                    child: TextButton.icon(
                      onPressed: () => back(current),
                      icon: const Icon(Icons.chevron_left),
                      label: Text(
                        current?.parentId == null
                            ? t('Все папки', 'All folders')
                            : s.folder(current!.parentId!).name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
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
              for (final f in children[null] ?? const <Folder>[])
                folderTile(f, children, byFolder),
              TextButton.icon(
                onPressed: () => edit(createFolder: true),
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
              for (final f in children[current.id] ?? const <Folder>[])
                folderTile(f, children, byFolder),
              for (final x in byFolder[current.id] ?? const <Exercise>[])
                exerciseTile(x),
              TextButton.icon(
                onPressed: () => edit(createFolder: true),
                icon: const Icon(Icons.create_new_folder_outlined),
                label: Text(t('Новая папка', 'New folder')),
              ),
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
