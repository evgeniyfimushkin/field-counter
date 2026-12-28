import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'exchange.dart';
import 'folder_path.dart';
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
  );

  Set<String>? selected;

  @override
  void didUpdateWidget(LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) selected = null;
  }

  void select(String id) => setState(() {
    final ids = selected ??= <String>{};
    if (!ids.add(id)) ids.remove(id);
    if (ids.isEmpty) selected = null;
  });

  String folderPath(String id) =>
      s.folderTrail(id).map((f) => f.name).join(' › ');

  Widget trail(Folder? current, ValueChanged<String?> jump) {
    final path = current == null ? <Folder>[] : s.folderTrail(current.id);
    // Keep the open folder visible even when the path is wider than the screen.
    return SizedBox(
      height: 48,
      child: ListView.builder(
        key: ValueKey('trail-${current?.id}'),
        reverse: true,
        scrollDirection: Axis.horizontal,
        itemCount: path.length + 1,
        itemBuilder: (_, index) {
          final f = index == path.length ? null : path[path.length - index - 1];
          final title = f?.name ?? t('Все папки', 'All folders');
          return Row(
            children: [
              if (f != null) const Icon(Icons.chevron_right, size: 16),
              if (index == 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                )
              else
                TextButton(onPressed: () => jump(f?.id), child: Text(title)),
            ],
          );
        },
      ),
    );
  }

  Future<void> emptyTrash() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Очистить корзину?', 'Empty trash?')),
        content: Text(
          t(
            'Все папки и упражнения из корзины будут удалены навсегда вместе с вложенными объектами и их историей. Отменить это действие нельзя.',
            'Permanently delete all trashed folders, exercises, their contents and history? This cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Удалить навсегда', 'Delete permanently')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) s.emptyTrash();
  }

  Future<void> moveItems(Set<String> ids) async {
    final folders = s.folders.where((f) => ids.contains(f.id)).toList();
    final exercises = s.exercises.where((x) => ids.contains(x.id)).toList();
    final folderNames = folders.map((f) => f.name).toSet();
    final names = exercises.map((x) => x.title).toSet();
    if (folders.isEmpty && exercises.isEmpty) return;
    final origin = folders.isEmpty
        ? exercises.first.folderId
        : folders.first.parentId;
    String? destination;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .8,
          child: StatefulBuilder(
            builder: (ctx, update) {
              final current = destination == null
                  ? null
                  : s.folder(destination!);
              final children = s.folders
                  .where(
                    (f) =>
                        !f.deleted &&
                        !ids.contains(f.id) &&
                        f.parentId == destination,
                  )
                  .toList();
              final conflict =
                  s.folders.any(
                    (f) =>
                        !f.deleted &&
                        !ids.contains(f.id) &&
                        f.parentId == destination &&
                        folderNames.contains(f.name),
                  ) ||
                  s.exercises.any(
                    (x) =>
                        !x.deleted &&
                        !ids.contains(x.id) &&
                        x.folderId == destination &&
                        names.contains(x.title),
                  );
              final needsFolder = current == null && exercises.isNotEmpty;
              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t('Куда переместить?', 'Move to…'),
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    trail(current, (id) => update(() => destination = id)),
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
                    if (conflict || needsFolder)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          conflict
                              ? t(
                                  'Здесь уже есть объект с таким именем.',
                                  'A name is already in use here.',
                                )
                              : t(
                                  'Выберите папку для упражнений.',
                                  'Choose a folder for the exercises.',
                                ),
                        ),
                      ),
                    FilledButton(
                      onPressed:
                          destination == origin || conflict || needsFolder
                          ? null
                          : () => Navigator.pop(ctx, true),
                      child: Text(
                        current == null && !needsFolder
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
      s.moveItems(ids, destination);
      setState(() => selected = null);
      toast(
        t('Перемещено объектов: ${ids.length}', 'Moved ${ids.length} items'),
      );
    } on FormatException {
      toast(
        t(
          'Не удалось переместить выбранные объекты',
          'Could not move selected items',
        ),
      );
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

  Future<void> remove(Set<String> ids) async {
    final groups = s.folders.where((f) => ids.contains(f.id));
    final name = ids.length > 1
        ? t('Выбрано объектов: ${ids.length}', 'Selected items: ${ids.length}')
        : groups.firstOrNull?.name ?? s.exercise(ids.single).title;
    if (await confirmTrash(context, s, name, group: groups.isNotEmpty) &&
        mounted) {
      s.trashItems(ids);
      setState(() => selected = null);
    }
  }

  Future<void> export({Folder? folder, Set<String>? ids}) async {
    final progress = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                folder?.name ??
                    (ids == null
                        ? t('Вся библиотека', 'Entire library')
                        : t(
                            'Выбрано объектов: ${ids.length}',
                            'Selected items: ${ids.length}',
                          )),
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
      final raw = exportLibrary(
        s,
        folderId: folder?.id,
        selectedIds: ids,
        progress: progress,
      );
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

  void clearSelection() => setState(() => selected = null);

  Widget actions(Set<String> ids, {bool toolbar = false}) {
    return PopupMenuButton<VoidCallback>(
      icon: const Icon(Icons.more_horiz),
      tooltip: t('Другие действия', 'More actions'),
      onSelected: (run) => run(),
      itemBuilder: (_) {
        final exercises = s.exercises.where((x) => ids.contains(x.id)).toList();
        final x = ids.length == 1 ? exercises.firstOrNull : null;
        final folder = ids.length == 1 && x == null
            ? s.folder(ids.single)
            : null;
        final planned = (s.plans[s.today] ?? const <String>[]).toSet();
        void plan(bool add) {
          s.setPlanned(exercises.map((item) => item.id).toSet(), add);
          clearSelection();
        }

        return [
          if (folder != null)
            PopupMenuItem(
              value: () {
                clearSelection();
                edit(folder: folder);
              },
              child: Text(t('Переименовать', 'Rename')),
            ),
          if (x != null) ...[
            PopupMenuItem(
              value: () {
                clearSelection();
                edit(exercise: x);
              },
              child: Text(t('Изменить', 'Edit')),
            ),
            PopupMenuItem(
              value: () {
                clearSelection();
                links(x);
              },
              child: Text(t('Связанные счётчики', 'Linked counters')),
            ),
          ],
          if (toolbar && exercises.any((item) => !planned.contains(item.id)))
            PopupMenuItem(
              value: () => plan(true),
              child: Text(t('Добавить в день', 'Add to today')),
            ),
          if (toolbar && exercises.any((item) => planned.contains(item.id)))
            PopupMenuItem(
              value: () => plan(false),
              child: Text(t('Скрыть из дня', 'Hide from today')),
            ),
          if (!toolbar)
            PopupMenuItem(
              value: () => moveItems(ids),
              child: Text(t('Переместить', 'Move')),
            ),
          PopupMenuItem(
            value: () =>
                folder == null ? export(ids: ids) : export(folder: folder),
            child: Text(t('Экспорт JSON', 'Export JSON')),
          ),
          if (x != null)
            PopupMenuItem(
              enabled: x.total > 0,
              value: () async {
                if (await confirmReset(context, s, x) && mounted) {
                  s.resetCounter(x.id);
                  clearSelection();
                }
              },
              child: Text(t('Сбросить до нуля', 'Reset to zero')),
            ),
          if (!toolbar)
            PopupMenuItem(
              value: () => remove(ids),
              child: Text(
                t('Удалить', 'Delete'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ];
      },
    );
  }

  Widget row({
    required String id,
    required String title,
    required String caption,
    bool? planned,
    required VoidCallback tap,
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
            if (selected == null && planned != null)
              IconButton(
                tooltip: planned
                    ? t('Скрыть из дня', 'Hide from today')
                    : t('Добавить в день', 'Add to today'),
                icon: Icon(
                  planned
                      ? Icons.check_circle_outline
                      : Icons.add_circle_outline,
                ),
                color: amber,
                onPressed: () => s.toggle(id),
              ),
            Expanded(
              child: InkWell(
                onTap: selected == null ? tap : () => select(id),
                onLongPress: () => select(id),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    selected == null && planned != null ? 3 : 14,
                    15,
                    0,
                    15,
                  ),
                  child: Row(
                    children: [
                      if (selected != null)
                        Icon(
                          selected!.contains(id)
                              ? Icons.check_box
                              : Icons.check_box_outline_blank,
                          color: amber,
                        )
                      else if (planned == null)
                        Icon(Icons.folder_outlined, color: amber, size: 23),
                      if (selected != null || planned == null)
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
                              _progressBar(fraction, color),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (selected == null) actions({id}),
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
      id: f.id,
      title: f.name,
      caption: caption,
      tap: () => setState(() => folderId = f.id),
      fraction: fraction,
    );
  }

  Widget exerciseTile(Exercise x) {
    final active = s.plans[s.today]?.contains(x.id) ?? false;
    return row(
      id: x.id,
      title: x.title,
      description: x.description,
      caption:
          '${x.total} / ${x.totalGoal}${active ? t('  ·  В плане', '  ·  Planned') : ''}',
      fraction: (x.total / x.totalGoal).clamp(0, 1),
      planned: active,
      tap: () => Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => _ExerciseCard(store: s, exercise: x),
        ),
      ),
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
      final ids = selected;
      return PopScope(
        canPop: !widget.active || current == null && !bin && ids == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!widget.active || didPop) return;
          if (ids != null) {
            setState(() => selected = null);
          } else if (current != null || bin) {
            back(current);
          }
        },
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (current != null)
                    trail(
                      current,
                      (id) => setState(() {
                        folderId = id;
                        selected = null;
                      }),
                    ),
                  if (bin)
                    TextButton.icon(
                      onPressed: () => back(null),
                      icon: const Icon(Icons.chevron_left),
                      label: Text(t('Все папки', 'All folders')),
                    ),
                  if (current == null)
                    Text(
                      bin ? t('Корзина', 'Trash') : t('Библиотека', 'Library'),
                      style: const TextStyle(
                        fontFamily: 'serif',
                        fontStyle: FontStyle.italic,
                        fontSize: 35,
                      ),
                    ),
                  if (ids != null)
                    Row(
                      children: [
                        IconButton(
                          onPressed: clearSelection,
                          icon: const Icon(Icons.close),
                          tooltip: t('Отмена', 'Cancel'),
                        ),
                        Expanded(
                          child: Text(
                            t(
                              'Выбрано: ${ids.length}',
                              'Selected: ${ids.length}',
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => moveItems({...ids}),
                          tooltip: t('Переместить', 'Move'),
                          icon: const Icon(Icons.drive_file_move_outline),
                        ),
                        IconButton(
                          onPressed: () => remove({...ids}),
                          tooltip: t('Удалить', 'Delete'),
                          icon: const Icon(Icons.delete_outline),
                          color: Theme.of(context).colorScheme.error,
                        ),
                        actions({...ids}, toolbar: true),
                      ],
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                key: ValueKey(bin ? 'trash' : current?.id),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                children: [
                  if (bin) ...[
                    if (deleted.isNotEmpty)
                      TextButton.icon(
                        onPressed: emptyTrash,
                        icon: const Icon(Icons.delete_forever_outlined),
                        label: Text(t('Очистить корзину', 'Empty trash')),
                      ),
                    if (deleted.isEmpty)
                      Text(t('Корзина пуста', 'Trash is empty')),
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
                    if (ids == null) ...[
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
                    ],
                  ] else ...[
                    for (final f in children[current.id] ?? const <Folder>[])
                      folderTile(f, children, byFolder),
                    for (final x in byFolder[current.id] ?? const <Exercise>[])
                      exerciseTile(x),
                    if (ids == null) ...[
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
                        onPressed: () => export(folder: current),
                        icon: const Icon(Icons.output),
                        label: Text(t('Экспорт JSON', 'Export JSON')),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

Widget _progressBar(double fraction, Color color) => SizedBox(
  height: 6,
  child: LayoutBuilder(
    builder: (_, c) {
      final n = (c.maxWidth / 8).floor().clamp(1, 100);
      return Row(
        children: [
          for (var i = 0; i < n; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 2),
                child: ColoredBox(
                  color: i < n * fraction ? color : const Color(0xff423a31),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
        ],
      );
    },
  ),
);

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.store, required this.exercise});
  final Store store;
  final Exercise exercise;

  @override
  Widget build(BuildContext context) {
    String t(String ru, String en) => store.english ? en : ru;
    final x = exercise;
    final amber = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Упражнение', 'Exercise')),
        actions: [
          TextButton.icon(
            onPressed: () => editItemDetails(
              context,
              store,
              folderId: x.folderId,
              exercise: x,
            ),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(t('Изменить', 'Edit')),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (_, child) {
            final done = x.total >= x.totalGoal;
            final color = done ? const Color(0xffb6d79a) : amber;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
              children: [
                FolderPath(store: store, folderId: x.folderId),
                const SizedBox(height: 12),
                Text(
                  x.title,
                  style: const TextStyle(
                    fontFamily: 'serif',
                    fontStyle: FontStyle.italic,
                    fontSize: 30,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 20),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xff231f1a),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('Общий прогресс', 'Overall progress'),
                          style: const TextStyle(color: Color(0xffb6ab98)),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${x.total} / ${x.totalGoal}${done ? " ✓" : ""}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 22,
                            color: color,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _progressBar(
                          (x.total / x.totalGoal).clamp(0, 1),
                          color,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                Text(
                  t('Описание и примеры', 'Description and examples'),
                  style: TextStyle(fontWeight: FontWeight.w600, color: amber),
                ),
                const SizedBox(height: 10),
                if (x.description.isEmpty)
                  Text(
                    t('Описания пока нет', 'No description yet'),
                    style: const TextStyle(color: Color(0xffb6ab98)),
                  )
                else
                  SelectionArea(
                    child: Text(
                      x.description,
                      style: const TextStyle(fontSize: 17, height: 1.55),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
