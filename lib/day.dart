import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'model.dart';
import 'orbit.dart';
import 'statistics.dart';

class DayPage extends StatefulWidget {
  const DayPage({super.key, required this.store, required this.library});
  final Store store;
  final VoidCallback library;
  @override
  State<DayPage> createState() => _DayState();
}

class _DayState extends State<DayPage> {
  Store get s => widget.store;
  String t(String ru, String en) => s.english ? en : ru;
  int? start;
  Future<void> quick() async {
    final name = TextEditingController(),
        description = TextEditingController(),
        total = TextEditingController(text: '25');
    final key = GlobalKey<FormState>();
    final folder = s.folders
        .where((x) => !x.deleted && x.extra['quick'] == true)
        .firstOrNull;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        Widget number(String label, TextEditingController c) => TextFormField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label),
          validator: (v) =>
              (int.tryParse(v ?? '') ?? 0) > 0 && int.parse(v!) <= 2147483647
              ? null
              : t('От 1 до 2147483647', '1 to 2147483647'),
        );
        return AlertDialog(
          scrollable: true,
          title: Text(t('Свой счётчик', 'New counter')),
          content: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  autofocus: true,
                  maxLength: 80,
                  controller: name,
                  decoration: InputDecoration(labelText: t('Название', 'Name')),
                  validator: (v) => v!.trim().isEmpty
                      ? t('Введите название', 'Enter name')
                      : s.exercises.any(
                          (x) =>
                              x.folderId == folder?.id && x.title == v.trim(),
                        )
                      ? t('Уже есть в библиотеке', 'Already in library')
                      : null,
                ),
                number(t('Цель', 'Goal'), total),
                const SizedBox(height: 16),
                TextFormField(
                  controller: description,
                  minLines: 2,
                  maxLines: 5,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    labelText: t(
                      'Описание и примеры',
                      'Description and examples',
                    ),
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t('Отмена', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(context, true);
              },
              child: Text(t('Добавить', 'Add')),
            ),
          ],
        );
      },
    );
    if (result == true && mounted) {
      final base = t('Мои упражнения', 'My exercises');
      var title = base;
      for (int i = 2; s.folders.any((f) => f.name == title); i++) {
        title = '$base $i';
      }
      final f = folder ?? s.addFolder(title);
      f.extra['quick'] = true;
      final x = s.addExercise(
        f.id,
        name.text,
        int.parse(total.text),
        int.parse(total.text),
      );
      x.description = description.text.trim();
      s.toggle(x.id);
    }
    // The route still uses its controllers until its closing animation ends.
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      name.dispose();
      description.dispose();
      total.dispose();
    });
  }

  Future<void> menu(Exercise x) async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(x.title, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: Text(t('Скрыть на сегодня', 'Hide for today')),
              onTap: () => Navigator.pop(ctx, 1),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(t('Удалить из библиотеки', 'Remove from library')),
              onTap: () => Navigator.pop(ctx, 2),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 1 && s.active().contains(x)) s.toggle(x.id);
    if (choice == 2) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(t('Переместить в корзину?', 'Move to trash?')),
          content: Text(t('История сохранится.', 'History is kept.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(t('Отмена', 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('Удалить', 'Delete')),
            ),
          ],
        ),
      );
      if (ok == true && mounted) s.trash(x.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = s.active(), day = s.today;
    final done = items.where((x) => x.total >= x.totalGoal).length;
    final amber = Theme.of(context).colorScheme.primary;
    Widget action() => TextButton.icon(
      onPressed: quick,
      icon: const Icon(Icons.add),
      label: Text(t('Свой счётчик', 'New counter')),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 8, 22),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('Сегодня', 'Today'),
                      style: const TextStyle(
                        fontFamily: 'serif',
                        fontStyle: FontStyle.italic,
                        fontSize: 38,
                      ),
                    ),
                    Text(
                      DateFormat.MMMEd(s.english ? 'en' : 'ru')
                          .format(DateTime.parse(day)),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: Color(0xffb6ab98),
                      ),
                    ),
                  ],
                ),
              ),
              if (items.isNotEmpty)
                Text(
                  '$done/${items.length} ✓',
                  style: TextStyle(fontFamily: 'monospace', color: amber),
                ),
              IconButton(
                tooltip: t('Комментарий', 'Comment'),
                icon: Icon(
                  s.comments.containsKey(day)
                      ? Icons.chat_bubble
                      : Icons.chat_bubble_outline,
                  color: amber,
                  size: 21,
                ),
                onPressed: () => editComment(context, s, day),
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        Icon(
                          Icons.calendar_month_outlined,
                          size: 58,
                          color: amber,
                        ),
                        const SizedBox(height: 22),
                        Text(
                          t('План на день пуст', 'No exercises yet'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          t(
                            'Выбери упражнения из библиотеки или создай свой счётчик.',
                            'Pick exercises from the library or create a counter.',
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: widget.library,
                            child: Text(
                              t('Открыть библиотеку', 'Open library'),
                            ),
                          ),
                        ),
                        action(),
                      ],
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  buildDefaultDragHandles: false,
                  itemCount: items.length,
                  onReorderStart: (i) {
                    start = i;
                    HapticFeedback.selectionClick();
                  },
                  onReorderEnd: (i) {
                    final old = start;
                    start = null;
                    if (old != null && i == old && old < items.length) {
                      menu(items[old]);
                    }
                  },
                  onReorderItem: s.reorder,
                  footer: Column(
                    children: [
                      TextButton(
                        onPressed: widget.library,
                        child: Text(t('＋ Из библиотеки', '＋ From library')),
                      ),
                      action(),
                    ],
                  ),
                  itemBuilder: (context, i) {
                    final x = items[i],
                        n = x.total,
                        today = x.history[day] ?? 0;
                    final color = n >= x.totalGoal
                        ? const Color(0xffb6d79a)
                        : amber;
                    void step(int d) {
                      if (day != s.today) return;
                      try {
                        s.step(x.id, d);
                        HapticFeedback.selectionClick();
                      } on FormatException {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              t(
                                'Достигнут предел счётчика',
                                'Counter limit reached',
                              ),
                            ),
                          ),
                        );
                      }
                    }

                    return Container(
                      key: ValueKey(x.id),
                      padding: const EdgeInsets.symmetric(vertical: 17),
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(color: Color(0xff524a3e)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: ReorderableDelayedDragStartListener(
                              index: i,
                              child: Semantics(
                                button: true,
                                onLongPress: () => menu(x),
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          OrbitPage(store: s, exercise: x),
                                    ),
                                  ),
                                  child: Container(
                                    color: Colors.transparent,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          x.title,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 16,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text.rich(
                                            TextSpan(
                                              text: '$n',
                                              children: [
                                                TextSpan(
                                                  text:
                                                      ' / ${x.totalGoal}${n >= x.totalGoal ? ' ✓' : ''}',
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    color: Color(0xffb6ab98),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 30,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        SizedBox(
                                          height: 8,
                                          width: double.infinity,
                                          child: CustomPaint(
                                            painter: _Segments(
                                              n / x.totalGoal,
                                              color,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 7),
                                        Text(
                                          "${t('Сегодня', 'Today')} +$today",
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 13,
                                            color: Color(0xffb6ab98),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          IconButton.outlined(
                            tooltip: t('Убавить', 'Subtract'),
                            onPressed: today == 0 ? null : () => step(-1),
                            style: IconButton.styleFrom(
                              minimumSize: const Size.square(46),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            icon: const Icon(Icons.remove),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: t('Добавить', 'Add'),
                            onPressed: () => step(1),
                            style: IconButton.styleFrom(
                              backgroundColor: color,
                              minimumSize: const Size.square(54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            icon: const Icon(Icons.add, size: 30),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _Segments extends CustomPainter {
  _Segments(this.progress, this.color);
  final double progress;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (double x = 0; x < size.width; x += 8) {
      final rect = Rect.fromLTWH(
        x,
        0,
        (size.width - x).clamp(0, 5),
        size.height,
      );
      canvas.drawRect(rect, paint..color = const Color(0xff423a31));
      if (progress > 0 && x < size.width * progress) {
        canvas.drawRect(rect, paint..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_Segments old) =>
      old.progress != progress || old.color != color;
}
