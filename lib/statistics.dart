import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'model.dart';

// Use UTC for arithmetic on the components of a calendar date, never for a
// conversion of the local timestamp. Even a DST change advances one cell.
DateTime _date(String key) => DateTime.parse('${key}T00:00:00Z');
const _day = Duration(days: 1);

String _stamp(String key, bool en) {
  final date = _date(key);
  final month =
      (en
              ? 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'
              : 'янв фев мар апр мая июн июл авг сен окт ноя дек')
          .split(' ')[date.month - 1];
  return '${date.day} $month ${date.year}';
}

List<String> _questions(bool en) => en
    ? ['What did I do well?', 'What could I have done better?']
    : ['Что сделал хорошо?', 'Что мог сделать лучше?'];

Future<void> editComment(BuildContext context, Store store, String date) async {
  if (date.compareTo(store.today) > 0) return;
  final en = store.english;
  final answers = [...?store.comments[date]];
  if (answers.isEmpty) answers.addAll(['', '']);
  final save = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(_stamp(date, en)),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < 2; i++) ...[
            Text(_questions(en)[i]),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: answers[i],
              minLines: 2,
              maxLines: 6,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              textCapitalization: TextCapitalization.sentences,
              onChanged: (text) => answers[i] = text.trim(),
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(en ? 'Cancel' : 'Отмена'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(en ? 'Save' : 'Сохранить'),
        ),
      ],
    ),
  );
  if (save != true) return;
  if (answers.every((a) => a.isEmpty)) {
    store.comments.remove(date);
  } else {
    store.comments[date] = answers;
  }
  store.changed();
}

enum _Period { day, week, month, all }

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key, required this.store});
  final Store store;
  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  Store get store => widget.store;
  bool get en => store.english;
  Color get amber => Theme.of(context).colorScheme.primary;
  String t(String ru, String english) => en ? english : ru;
  _Period? period = _Period.day;
  bool open = false, expanded = false;
  String? anchor;
  late String from, to;
  late DateTime month;

  @override
  void initState() {
    super.initState();
    from = to = store.today;
    month = _date(to);
  }

  (String, String) bounds() {
    final today = store.today;
    final now = _date(today);
    switch (period) {
      case _Period.day:
        return (today, today);
      case _Period.week:
        return (dateKey(now.subtract(_day * (now.weekday - 1))), today);
      case _Period.month:
        return (dateKey(DateTime.utc(now.year, now.month)), today);
      case _Period.all:
        var first = today;
        for (final dates in [
          store.comments.keys,
          store.plans.keys,
          for (final x in store.exercises) x.history.keys,
        ]) {
          for (final key in dates) {
            if (key.compareTo(first) < 0) first = key;
          }
        }
        return (first, today);
      case null:
        return (from, to);
    }
  }

  void preset(_Period p) => setState(() {
    period = p;
    anchor = null;
    month = _date(store.today);
  });

  void choose(String key, {bool jump = false}) => setState(() {
    period = null;
    if (jump || anchor == null) {
      from = to = key;
      anchor = jump ? null : key;
    } else {
      final order = [anchor!, key]..sort();
      from = order.first;
      to = order.last;
      anchor = null;
    }
    if (jump) {
      month = _date(key);
      open = false;
    }
  });

  Widget calendar(String start, String end, Set<String> marked) {
    final first = DateTime.utc(month.year, month.month);
    final days = DateTime.utc(month.year, month.month + 1, 0).day;
    final offset = first.weekday - 1;
    final today = store.today;
    final title = t(
      'Январь Февраль Март Апрель Май Июнь Июль Август Сентябрь Октябрь Ноябрь Декабрь',
      'January February March April May June July August September October November December',
    ).split(' ')[month.month - 1];
    Widget cell(int n) {
      if (n < 1 || n > days) return const SizedBox.shrink();
      final k = dateKey(DateTime.utc(month.year, month.month, n));
      final edge = k == start || k == end;
      final middle = k.compareTo(start) > 0 && k.compareTo(end) < 0;
      final ink = edge ? const Color(0xff181613) : amber;
      final note = marked.contains(k);
      return Semantics(
        label: _stamp(k, en) + (note ? t(', комментарий', ', comment') : ''),
        selected: edge || middle,
        button: true,
        child: Material(
          color: edge
              ? amber
              : middle
              ? amber.withValues(alpha: .13)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(edge ? 6 : 0),
          child: InkWell(
            onTap: k.compareTo(today) > 0 ? null : () => choose(k),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$n',
                    style: TextStyle(
                      color: edge
                          ? ink
                          : k.compareTo(today) > 0
                          ? Theme.of(context).disabledColor
                          : null,
                      fontWeight: k == today
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  CircleAvatar(
                    radius: 2,
                    backgroundColor: note ? ink : Colors.transparent,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: t('Предыдущий месяц', 'Previous month'),
              onPressed: first.year == 1 && first.month == 1
                  ? null
                  : () => setState(
                      () => month = DateTime.utc(month.year, month.month - 1),
                    ),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(child: Center(child: Text('$title ${month.year}'))),
            IconButton(
              tooltip: t('Следующий месяц', 'Next month'),
              onPressed: today.startsWith(dateKey(first).substring(0, 7))
                  ? null
                  : () => setState(
                      () => month = DateTime.utc(month.year, month.month + 1),
                    ),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Table(
          children: [
            TableRow(
              children: [
                for (final s in t(
                  'Пн Вт Ср Чт Пт Сб Вс',
                  'Mo Tu We Th Fr Sa Su',
                ).split(' '))
                  Center(
                    child: Text(
                      s,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
            for (int i = 1 - offset; i <= days; i += 7)
              TableRow(children: [for (int j = 0; j < 7; j++) cell(i + j)]),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                anchor == null
                    ? t('Точка под датой · комментарий', 'Dot · comment')
                    : t('Выбери конец периода', 'Choose end date'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            TextButton(
              onPressed: () => preset(_Period.day),
              child: Text(t('Сегодня', 'Today')),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> adjust(String day) async {
    final values = <String, int>{};
    final form = GlobalKey<FormState>();
    final items = store.exercises
        .where((x) => store.visible(x) || x.history.containsKey(day))
        .toList();
    final apply = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_stamp(day, en)),
        scrollable: true,
        content: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('Ноль убирает результат.', 'Zero removes the result.')),
              for (final x in items)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: TextFormField(
                    initialValue: '${x.history[day] ?? 0}',
                    decoration: InputDecoration(
                      labelText: x.title,
                      helperText: store.folder(x.folderId).name,
                      border: const OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (text) {
                      final n = int.tryParse(text ?? '');
                      if (n == null ||
                          n < 0 ||
                          n >
                              9007199254740991 -
                                  x.total +
                                  (x.history[day] ?? 0)) {
                        return t('Проверь число', 'Invalid number');
                      }
                      return null;
                    },
                    onSaved: (text) => values[x.id] = int.parse(text!),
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
              if (!form.currentState!.validate()) return;
              form.currentState!.save();
              Navigator.pop(context, true);
            },
            child: Text(t('Сохранить', 'Save')),
          ),
        ],
      ),
    );
    if (!mounted || apply != true) return;
    for (final e in values.entries) {
      store.setCount(e.key, day, e.value);
    }
    setState(() => anchor = null);
  }

  Widget result(Exercise x, int n, int? goal) {
    final color = goal != null && n >= goal ? const Color(0xffb6d79a) : amber;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  x.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  goal == null ? '$n' : '$n / $goal',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    color: color,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
          if (goal != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  for (var i = 0; i < 32; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: ColoredBox(
                          color: const Color(0xff423a31),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: (n * 32 / goal - i)
                                .clamp(0, 1)
                                .toDouble(),
                            child: SizedBox(
                              height: 6,
                              child: ColoredBox(color: color),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Text(
            store.folder(x.folderId).name,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const Divider(height: 16),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final (start, end) = bounds();
      final single = start == end && (period == null || period == _Period.day);
      bool inRange(String k) =>
          k.compareTo(start) >= 0 && k.compareTo(end) <= 0;
      final marked = store.comments.entries
          .where((e) => e.value.any((v) => v.trim().isNotEmpty))
          .map((e) => e.key)
          .toSet();
      final keys = marked.where(inRange).toList()
        ..sort((a, b) => b.compareTo(a));
      final planned = {
        for (final e in store.plans.entries)
          if (inRange(e.key)) ...e.value,
      };
      final totals = <Exercise, int>{};
      for (final x in store.exercises) {
        final n = x.history.entries
            .where((e) => inRange(e.key))
            .fold<int>(0, (n, e) => n + e.value);
        if (n > 0 || planned.contains(x.id) || !single && store.visible(x)) {
          totals[x] = n;
        }
      }
      final labels = t(
        'День|Неделя|Месяц|Всё время',
        'Day|Week|Month|All time',
      ).split('|');
      final active = period ?? (single ? _Period.day : null);
      final questions = _questions(en);
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            t('Итоги', 'Results'),
            style: const TextStyle(
              fontFamily: 'serif',
              fontStyle: FontStyle.italic,
              fontSize: 36,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.calendar_today_outlined, size: 18),
              onPressed: () => setState(() {
                open = !open;
                if (!open) anchor = null;
              }),
              label: Text(
                '${_stamp(start, en)}${start == end ? '' : ' — ${_stamp(end, en)}'} ${open ? '▴' : '▾'}',
              ),
            ),
          ),
          Row(
            children: [
              for (final p in _Period.values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: TextButton(
                      onPressed: () => preset(p),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        backgroundColor: p == active
                            ? amber
                            : const Color(0xff231f1a),
                        foregroundColor: p == active
                            ? const Color(0xff181613)
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                        textStyle: const TextStyle(fontSize: 13),
                      ),
                      child: Text(labels[p.index], textAlign: TextAlign.center),
                    ),
                  ),
                ),
            ],
          ),
          if (open) calendar(start, end, marked),
          const SizedBox(height: 12),
          if (totals.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                t(
                  'За этот период пока нет результатов',
                  'No results during this period',
                ),
              ),
            ),
          for (final e in totals.entries)
            result(
              e.key,
              e.value,
              single
                  ? e.key.goal
                  : period == _Period.week
                  ? e.key.weeklyGoal
                  : null,
            ),
          if (single &&
              start != store.today &&
              store.exercises.any(
                (x) => store.visible(x) || x.history.containsKey(start),
              ))
            TextButton(
              onPressed: () => adjust(start),
              child: Text(t('Изменить результаты', 'Edit results')),
            ),
          Material(
            color: const Color(0xff231f1a),
            borderRadius: BorderRadius.circular(8),
            child: ListTile(
              leading: Icon(Icons.chat_bubble_outline, size: 19, color: amber),
              title: Text(
                t('Комментарии', 'Comments'),
                style: TextStyle(color: amber),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${keys.length}'),
                  Icon(expanded ? Icons.expand_less : Icons.expand_more),
                ],
              ),
              onTap: () => setState(() => expanded = !expanded),
            ),
          ),
          if (expanded) ...[
            if (keys.isEmpty && !single)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  t(
                    'За этот период комментариев нет',
                    'No comments during this period',
                  ),
                ),
              ),
            for (final k in keys) ...[
              if (!single)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => choose(k, jump: true),
                    child: Text('${_stamp(k, en)} ›'),
                  ),
                ),
              for (var i = 0; i < 2; i++)
                if (store.comments[k]![i].trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    questions[i],
                    style: TextStyle(color: amber, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(store.comments[k]![i]),
                ],
              const Divider(height: 24),
            ],
            if (single)
              TextButton.icon(
                onPressed: () {
                  anchor = null;
                  editComment(context, store, start);
                },
                icon: Icon(keys.isEmpty ? Icons.add : Icons.edit_outlined),
                label: Text(
                  keys.isEmpty
                      ? t('Добавить комментарий', 'Add comment')
                      : t('Изменить комментарий', 'Edit comment'),
                ),
              ),
          ],
        ],
      );
    },
  );
}
