import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'github_updates.dart';
import 'model.dart';

const _installer = MethodChannel('field_counter/updates');
final _updates = GitHubUpdates(releaseRepository);
const _invite = String.fromEnvironment('TESTFLIGHT_CODE');

/// The iOS update schedule is managed by TestFlight, not by the app.
Future<void> checkAtLaunch(BuildContext context, Store store) async {
  if (!Platform.isAndroid || !store.autoCheck) return;
  try {
    final current = await PackageInfo.fromPlatform();
    final release = await _updates.check(current.version);
    if (release == null ||
        !context.mounted ||
        !store.autoCheck ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${store.english ? "Update available" : "Доступно обновление"} · ${release.version}',
        ),
        action: SnackBarAction(
          label: store.english ? 'Details' : 'Подробнее',
          onPressed: () {
            if (context.mounted) {
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => SettingsPage(store: store, release: release),
                ),
              );
            }
          },
        ),
      ),
    );
  } catch (_) {
    // Offline starts are expected. Manual checks report errors.
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.store, this.release});
  final Store store;
  final ApkRelease? release;
  @override
  State<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsPage> {
  Store get store => widget.store;
  String t(String ru, String en) => store.english ? en : ru;
  String? _version;
  ApkRelease? _release;
  bool _busy = false, _hasPrevious = false;
  double? _download;
  String? _status;

  @override
  void initState() {
    super.initState();
    _release = widget.release;
    _loadInfo();
  }

  Future<File> _previous() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/before-restore.json');
  }

  Future<void> _loadInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {
      /* Manual check retries later. */
    }
    try {
      final available = await (await _previous()).exists();
      if (mounted) setState(() => _hasPrevious = available);
    } catch (_) {
      /* Restore requires writable app storage. */
    }
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _run(Future<void> Function() task, String error) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } catch (_) {
      _message(error);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _download = null;
        });
      }
    }
  }

  Future<void> _check() async {
    setState(() {
      _release = null;
      _status = null;
    });
    final info = await PackageInfo.fromPlatform();
    final result = await _updates.check(info.version);
    if (!mounted) return;
    setState(() {
      _version = info.version;
      _release = result;
      if (result == null) _status = t('Новых релизов нет', 'No newer release');
    });
  }

  Future<void> _install() async {
    final release = _release!;
    setState(() {
      _download = 0;
      _status = null;
    });
    try {
      final file = await downloadApk(release, await getTemporaryDirectory(), (
        p,
      ) {
        if (mounted && (_download == null || p == 1 || p - _download! >= .01)) {
          setState(() => _download = p);
        }
      });
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final opened = await _installer.invokeMethod<bool>('install', {
        'path': file.path,
        'version': release.version,
      });
      if (!mounted) return;
      setState(
        () => _status = opened == true
            ? t('Запущен установщик Android', 'Android installer opened')
            : t(
                'Если разрешили установку, нажмите «Обновить» ещё раз.',
                'After granting permission, tap Update again.',
              ),
      );
    } on FormatException {
      _message(
        t(
          'Ошибка проверки источника, размера или SHA-256. Установка отменена.',
          'Source, size or SHA-256 check failed. Installation stopped.',
        ),
      );
    } on PlatformException catch (e) {
      if (e.code != 'invalid') rethrow;
      _message(
        t(
          'Не совпадает подпись, пакет или версия приложения.',
          'Signing key, package or version mismatch.',
        ),
      );
    }
  }

  Future<void> _open(Uri url) async {
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw const FormatException('Unable to open link');
    }
  }

  Future<void> _share() async {
    final box = context.findRenderObject()! as RenderBox;
    final bytes = utf8.encode(jsonEncode(store.toJson()));
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/json')],
        fileNameOverrides: ['field-counter-backup-${store.today}.json'],
        sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _restore({bool previous = false}) async {
    final backup = await _previous();
    String raw;
    if (previous) {
      raw = await backup.readAsString();
    } else {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (picked == null) return;
      raw = utf8.decode(await picked.readAsBytes());
    }
    final next = Store.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    if (!mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Заменить все данные?', 'Replace all data?')),
        content: Text(
          t(
            'Упражнений в копии: ${next.exercises.length}. Планы, записи, настройки и история будут заменены. Текущее состояние сохранится до следующего восстановления.',
            'Backup contains ${next.exercises.length} exercises. Plans, notes, settings and history will be replaced. Current data is retained until the next restore.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Заменить', 'Replace')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final snapshot = jsonEncode(store.toJson());
    final temp = File('${backup.path}.tmp');
    await temp.writeAsString(snapshot, flush: true);
    if (!mounted || jsonEncode(store.toJson()) != snapshot) return;
    await temp.rename(backup.path);
    if (!mounted) return;
    store.replaceWith(next);
    setState(() => _hasPrevious = true);
    _message(t('Данные восстановлены', 'Data restored'));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final r = _release;
      final linkError = t('Не удалось открыть ссылку', 'Could not open link');
      final restoreError = t(
        'Не удалось восстановить копию. Проверьте формат и свободное место.',
        'Could not restore. Check backup format and free space.',
      );
      Widget heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Text(text, style: Theme.of(context).textTheme.titleLarge),
      );
      return Scaffold(
        appBar: AppBar(title: Text(t('Настройки', 'Settings'))),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
            children: [
              heading(t('Обновления', 'Updates')),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.open_in_new, size: 18),
                        onPressed: _busy
                            ? null
                            : () => _run(
                                () => _open(
                                  Uri.https(
                                    'github.com',
                                    '/$releaseRepository',
                                  ),
                                ),
                                linkError,
                              ),
                        label: const Text('GitHub Releases'),
                      ),
                    ),
                  ),
                  if (_version != null) Text('v$_version'),
                ],
              ),
              if (Platform.isAndroid) ...[
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('Проверять при запуске', 'Check at launch')),
                  value: store.autoCheck,
                  onChanged: (value) {
                    store.autoCheck = value;
                    store.changed();
                  },
                ),
                if (r != null) ...[
                  Text(
                    'v${r.version} · ${(r.bytes / 1048576).toStringAsFixed(1)} ${t("МБ", "MB")}',
                  ),
                  if (r.notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(r.notes),
                    ),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            _install,
                            t(
                              'Не удалось загрузить или открыть APK',
                              'Failed to download or open APK',
                            ),
                          ),
                    child: Text(t('Обновить', 'Update')),
                  ),
                ],
                if (_status != null) Text(_status!),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          _check,
                          t(
                            'Ошибка проверки. Проверьте подключение и повторите позже.',
                            'Check failed. Check your connection and retry later.',
                          ),
                        ),
                  child: Text(t('Проверить обновления', 'Check for updates')),
                ),
              ] else if (Platform.isIOS) ...[
                Text(
                  t(
                    'Автообновления настраиваются в TestFlight.',
                    'Manage automatic updates in TestFlight.',
                  ),
                ),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => _open(
                            Uri.https(
                              'testflight.apple.com',
                              _invite.isEmpty ? '/' : '/join/$_invite',
                            ),
                          ),
                          linkError,
                        ),
                  child: Text(
                    _invite.isEmpty
                        ? t('О TestFlight', 'About TestFlight')
                        : t('Открыть TestFlight', 'Open TestFlight'),
                  ),
                ),
              ],
              if (_busy) LinearProgressIndicator(value: _download),
              heading(t('Язык приложения', 'App language')),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Русский')),
                  ButtonSegment(value: true, label: Text('English')),
                ],
                selected: {store.english},
                onSelectionChanged: (v) {
                  _status = null;
                  store.english = v.first;
                  store.changed();
                },
              ),
              heading(t('Резервная копия', 'Backup')),
              Text(
                t(
                  'Полная копия содержит личные комментарии и историю в открытом виде. Храните JSON в безопасном месте.',
                  'The unencrypted JSON includes your personal notes and history. Store it privately.',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(
                        _share,
                        t('Не удалось создать копию', 'Backup failed'),
                      ),
                icon: const Icon(Icons.ios_share),
                label: Text(t('Поделиться копией', 'Share backup')),
              ),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() => _restore(), restoreError),
                icon: const Icon(Icons.restore),
                label: Text(t('Восстановить из файла', 'Restore from file')),
              ),
              if (_hasPrevious)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () =>
                            _run(() => _restore(previous: true), restoreError),
                  child: Text(
                    t('Вернуть данные до замены', 'Undo latest restore'),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
