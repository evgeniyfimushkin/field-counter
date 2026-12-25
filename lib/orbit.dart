import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'model.dart';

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

class _OrbitPageState extends State<OrbitPage> {
  Store get store => widget.store;
  Exercise get x => widget.exercise;
  String t(String ru, String en) => store.english ? en : ru;
  bool expanded = false;
  double drag = 0;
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
    setState(() => expanded = x.description.isNotEmpty);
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

  Widget description() {
    final empty = x.description.isEmpty;
    void toggle() => setState(() => expanded = !expanded);
    final handle = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => drag = 0,
      onVerticalDragUpdate: (d) => drag += d.delta.dy,
      onVerticalDragEnd: (_) {
        if (!empty && drag.abs() > 14) setState(() => expanded = drag < 0);
      },
      onTap: empty ? edit : toggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Column(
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
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  empty
                      ? Icons.add
                      : expanded
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_arrow_up,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
            if (!empty && !expanded) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  x.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: _body,
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: toggle,
                  child: Text(t('Читать полностью', 'Read more')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
      ),
      child: expanded
          ? Column(
              children: [
                handle,
                Expanded(
                  child: Scrollbar(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                      child: SizedBox(
                        width: double.infinity,
                        child: SelectableText(x.description, style: _body),
                      ),
                    ),
                  ),
                ),
              ],
            )
          : handle,
    );
  }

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
          actions: [
            IconButton(
              tooltip: t('Изменить описание', 'Edit description'),
              onPressed: edit,
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final compact =
                        c.maxHeight <
                        440 * MediaQuery.textScalerOf(context).scale(1);
                    if (expanded) {
                      return Column(
                        children: [
                          if (!compact) heading(),
                          Expanded(child: description()),
                        ],
                      );
                    }
                    if (compact) {
                      return ListView(
                        children: [
                          heading(),
                          SizedBox(
                            height: 205,
                            child: meter(count, goal, color),
                          ),
                          description(),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        heading(),
                        Expanded(child: meter(count, goal, color)),
                        description(),
                      ],
                    );
                  },
                ),
              ),
              controls(count, color),
            ],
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
