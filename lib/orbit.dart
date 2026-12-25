import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'model.dart';
import 'item_actions.dart';

enum _Command { edit, reset, trash }

const _muted = Color(0xffc7baa6);
const _panel = Color(0xff26211c);
const _mono = TextStyle(fontFamily: 'monospace');
const _body = TextStyle(fontSize: 17, height: 1.53);

class OrbitPage extends StatefulWidget {
  const OrbitPage({super.key, required this.store, required this.exercise});
  final Store store;
  final Exercise exercise;
  @override
  State<OrbitPage> createState() => _OrbitPageState();
}

class _OrbitPageState extends State<OrbitPage>
    with SingleTickerProviderStateMixin {
  Store get store => widget.store;
  Exercise get x => widget.exercise;
  String t(String ru, String en) => store.english ? en : ru;
  late final sheet = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  bool get expanded => sheet.value >= .5;
  double startExtent = 0;

  void settle(bool open) {
    final target = open ? 1.0 : 0.0;
    final distance = (target - sheet.value).abs();
    sheet.animateTo(
      target,
      duration: Duration(milliseconds: (110 + 150 * distance).round()),
      curve: Curves.easeOutCubic,
    );
  }

  void finishDrag(double velocity, double travel) {
    final moved = (sheet.value - startExtent) * travel;
    final bool open;
    if (velocity.abs() > 550) {
      open = velocity < 0;
    } else if (moved.abs() > math.min(72, travel * .35)) {
      open = moved > 0;
    } else {
      open = expanded;
    }
    settle(open);
  }

  late final String day;
  late final Timer timer;

  @override
  void initState() {
    super.initState();
    day = store.today;
    timer = Timer.periodic(const Duration(seconds: 5), (_) => checkDay());
  }

  bool checkDay() {
    if (day == store.today) return true;
    if (ModalRoute.isCurrentOf(context) == true) Navigator.pop(context);
    return false;
  }

  @override
  void dispose() {
    timer.cancel();
    sheet.dispose();
    super.dispose();
  }

  void step(int delta) {
    if (!checkDay()) return;
    try {
      store.step(x.id, delta);
      HapticFeedback.selectionClick();
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('Достигнут предел счётчика', 'Counter limit reached'),
          ),
        ),
      );
    }
  }

  Future<void> edit() async {
    final text = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _Editor(exercise: x, english: store.english),
      ),
    );
    if (text == null || !mounted) return;
    x.description = text.trim();
    store.changed();
    if (x.description.isEmpty) {
      sheet.value = 0;
    } else {
      settle(true);
    }
  }

  Future<void> runCommand(_Command command) async {
    switch (command) {
      case _Command.edit:
        await editItemDetails(
          context,
          store,
          folderId: x.folderId,
          exercise: x,
        );
        if (mounted && x.description.isEmpty) sheet.value = 0;
      case _Command.trash:
        if (await confirmTrash(context, store, x.title) && mounted) {
          store.trash(x.id);
          Navigator.pop(context);
        }
      case _Command.reset:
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
        if (ok == true && mounted) store.resetCounter(x.id);
    }
  }

  Widget actions() {
    PopupMenuItem<_Command> entry(_Command value, IconData icon, String text) =>
        PopupMenuItem(
          value: value,
          enabled: value != _Command.reset || x.total > 0,
          child: Row(
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Flexible(child: Text(text)),
            ],
          ),
        );
    return PopupMenuButton<_Command>(
      icon: const Icon(Icons.more_vert),
      tooltip: t('Действия', 'Actions'),
      onSelected: runCommand,
      itemBuilder: (_) => [
        entry(_Command.edit, Icons.edit_outlined, t('Редактировать', 'Edit')),
        entry(
          _Command.reset,
          Icons.restart_alt,
          t('Сбросить до нуля', 'Reset to zero'),
        ),
        entry(_Command.trash, Icons.delete_outline, t('Удалить', 'Delete')),
      ],
    );
  }

  Widget heading() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '///  ',
              style: _mono.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            Expanded(
              child: Text(
                store.folder(x.folderId).name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _mono.copyWith(color: _muted, fontSize: 13),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          x.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'serif',
            fontStyle: FontStyle.italic,
            fontSize: 31,
            height: 1.2,
          ),
        ),
      ],
    ),
  );

  Widget meter(int count, int goal, Color color) {
    final fraction = (count / goal).clamp(0.0, 1.0);
    final status = count >= goal
        ? t('Цель достигнута ✓', 'Goal reached ✓')
        : t('Осталось ${goal - count}', '${goal - count} left');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 250,
                  maxHeight: 250,
                ),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: CustomPaint(
                    painter: _Dial(fraction, color),
                    child: FractionallySizedBox(
                      widthFactor: .68,
                      heightFactor: .67,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$count',
                              style: _mono.copyWith(
                                fontSize: 66,
                                height: 1.1,
                                color: color,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              t('из $goal', 'of $goal'),
                              style: _mono.copyWith(
                                fontSize: 17,
                                color: _muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 9),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${(100 * fraction).floor()}%   ·   $status',
              style: _mono.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget description(double travel, double previewHeight) {
    final empty = x.description.isEmpty;
    void toggle() => settle(!expanded);
    final handle = GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onVerticalDragStart: empty
          ? null
          : (_) {
              sheet.stop();
              startExtent = sheet.value;
            },
      onVerticalDragUpdate: empty
          ? null
          : (d) {
              sheet.value -= d.delta.dy / travel;
            },
      onVerticalDragEnd: empty
          ? null
          : (d) => finishDrag(d.primaryVelocity ?? 0, travel),
      onVerticalDragCancel: empty ? null : () => settle(expanded),
      onTap: empty ? edit : toggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!empty)
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xff807364),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    empty
                        ? t('Добавить описание', 'Add description')
                        : t('Описание', 'Description'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (!empty)
                  IconButton(
                    tooltip: t('Изменить описание', 'Edit description'),
                    onPressed: edit,
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                Transform.rotate(
                  angle: empty ? 0 : sheet.value * math.pi,
                  child: Icon(
                    empty ? Icons.add : Icons.keyboard_arrow_up,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
      ),
      child: Column(
        children: [
          handle,
          if (!empty)
            Expanded(
              child: sheet.value == 0
                  ? GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: toggle,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: ClipRect(
                                child: Text(
                                  x.description,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: _body,
                                ),
                              ),
                            ),
                            if (previewHeight >= 145)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                  ),
                                  onPressed: toggle,
                                  child: Text(
                                    t('Читать полностью', 'Read more'),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  : Scrollbar(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        child: SizedBox(
                          width: double.infinity,
                          child: SelectableText(x.description, style: _body),
                        ),
                      ),
                    ),
            ),
        ],
      ),
    );
  }

  Widget orbit(int count, int goal, Color color) => LayoutBuilder(
    builder: (context, c) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final compact = c.maxHeight < 420 * scale;
      return Column(
        children: [
          if (!compact) heading(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, room) {
                // Keep the dial stationary underneath the moving sheet.
                final height = room.maxHeight;
                final header = 34.0 + math.max(32.0, 25 * scale);
                final preview = x.description.isEmpty
                    ? header
                    : math.max(
                        header,
                        math.min(62 + 79 * scale + 48, height * .48),
                      );
                final travel = math.max(1.0, height - preview);
                final dial = meter(count, goal, color);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: travel,
                      child: ExcludeSemantics(
                        excluding: expanded,
                        child: compact
                            ? ListView(
                                primary: false,
                                padding: EdgeInsets.zero,
                                children: [
                                  heading(),
                                  SizedBox(
                                    height: math.max(164, travel - 110),
                                    child: dial,
                                  ),
                                ],
                              )
                            : dial,
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      top: travel * (1 - sheet.value),
                      child: description(travel, preview),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      );
    },
  );

  Widget controls(int count, Color color) {
    final today = x.history[day] ?? 0;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: const BoxDecoration(
        color: _panel,
        border: Border(top: BorderSide(color: Color(0xff463d31))),
      ),
      child: Row(
        children: [
          IconButton.outlined(
            tooltip: t('Убавить', 'Subtract'),
            onPressed: today == 0 ? null : () => step(-1),
            style: IconButton.styleFrom(
              minimumSize: const Size.square(60),
              shape: shape,
            ),
            icon: const Icon(Icons.remove, size: 30),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Semantics(
                liveRegion: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        expanded ? '$count / ${x.totalGoal}' : '+$today',
                        style: _mono.copyWith(
                          fontSize: 22,
                          color: expanded ? color : null,
                        ),
                      ),
                      Text(
                        expanded
                            ? t('Сегодня +$today', 'Today +$today')
                            : t('Сегодня', 'Today'),
                        style: _mono.copyWith(fontSize: 12, color: _muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Tooltip(
            message: t('Добавить', 'Add'),
            child: SizedBox(
              width: 98,
              height: 60,
              child: FilledButton(
                onPressed: () => step(1),
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  padding: EdgeInsets.zero,
                  shape: shape,
                ),
                child: const FittedBox(
                  child: Text(
                    '+1',
                    style: TextStyle(fontFamily: 'monospace', fontSize: 29),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final count = x.total, goal = x.totalGoal;
      final color = count >= goal
          ? const Color(0xffb6d79a)
          : Theme.of(context).colorScheme.primary;
      return Scaffold(
        appBar: AppBar(
          leadingWidth: 108,
          leading: TextButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.chevron_left),
            label: FittedBox(child: Text(t('День', 'Day'))),
          ),
          title: Text(
            'FIELD COUNTER',
            style: _mono.copyWith(
              letterSpacing: 1,
              fontSize: 12,
              color: _muted,
            ),
          ),
          centerTitle: true,
          actions: [actions()],
        ),
        body: SafeArea(
          child: AnimatedBuilder(
            animation: sheet,
            builder: (_, child) => Column(
              children: [
                Expanded(child: orbit(count, goal, color)),
                controls(count, color),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Dial extends CustomPainter {
  const _Dial(this.progress, this.color);
  final double progress;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    const turn = 2 * math.pi;
    final center = size.center(Offset.zero), radius = size.shortestSide / 2;
    final paint = Paint()
      ..strokeWidth = 1.5
      ..color = const Color(0xff745b3d);
    for (var i = 0; i < 100; i++) {
      final unit = Offset.fromDirection(turn * i / 100);
      canvas.drawLine(
        center + unit * radius * .99,
        center + unit * radius * (i % 5 == 0 ? 0.93 : 0.96),
        paint,
      );
    }
    final circle = Rect.fromCircle(center: center, radius: radius * .85);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * .088
      ..color = const Color(0xff473c2f);
    canvas.drawOval(circle, paint);
    if (progress > 0) {
      canvas.drawArc(
        circle,
        -math.pi / 2,
        turn * progress,
        false,
        paint
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_Dial old) =>
      old.progress != progress || old.color != color;
}

class _Editor extends StatefulWidget {
  const _Editor({required this.exercise, required this.english});
  final Exercise exercise;
  final bool english;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final controller = TextEditingController(
    text: widget.exercise.description,
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.exercise.title),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: Text(widget.english ? 'Save' : 'Сохранить'),
        ),
      ],
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: TextField(
          controller: controller,
          autofocus: true,
          expands: true,
          minLines: null,
          maxLines: null,
          textAlignVertical: TextAlignVertical.top,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          style: _body,
          decoration: InputDecoration(
            labelText: widget.english
                ? 'Description and examples'
                : 'Описание и примеры',
            alignLabelWithHint: true,
          ),
        ),
      ),
    ),
  );
}
