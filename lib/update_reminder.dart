import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'github_updates.dart';
import 'model.dart';

const _installer = MethodChannel('field_counter/updates');
final updates = GitHubUpdates(releaseRepository);

class UpdateReminder {
  UpdateReminder({this.marker, this.lookup});
  final File? marker;
  final Future<(String, ApkRelease?)> Function()? lookup;
  bool _checking = false;
  String? _checkedDay;

  Future<(String, ApkRelease?)> _latest() async {
    final current = (await PackageInfo.fromPlatform()).version;
    return (current, await updates.check(current));
  }

  Future<void> check(BuildContext context, Store store) async {
    bool ready() =>
        context.mounted &&
        store.autoCheck &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true;
    if (_checking || !ready() || _checkedDay == store.today) return;
    _checking = true;
    try {
      final file =
          marker ??
          File(
            '${(await getApplicationSupportDirectory()).path}/last-update-prompt',
          );
      if (await file.exists() && await file.readAsString() == store.today) {
        _checkedDay = store.today;
        return;
      }
      if (!ready()) return;
      final (version, release) = await (lookup ?? _latest)();
      if (!context.mounted || !ready()) return;
      if (release == null) return;
      _checkedDay = store.today;
      final dialog = showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => UpdateDialog(
          version: version,
          release: release,
          english: store.english,
        ),
      );
      await file.writeAsString(store.today, flush: true);
      await dialog;
    } catch (_) {
      // Offline launches are normal. Settings report manual check failures.
    } finally {
      _checking = false;
    }
  }
}

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({
    super.key,
    required this.version,
    required this.release,
    required this.english,
    this.startNow = false,
    this.download = _download,
  });
  final String version;
  final ApkRelease release;
  final bool english, startNow;
  final Future<File> Function(ApkRelease, ValueChanged<double>) download;
  static Future<File> _download(
    ApkRelease release,
    ValueChanged<double> progress,
  ) async => downloadApk(release, await getTemporaryDirectory(), progress);
  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  String t(String ru, String en) => widget.english ? en : ru;
  double? progress;
  String? status;

  @override
  void initState() {
    super.initState();
    if (widget.startNow) _install();
  }

  Future<void> _install() async {
    if (progress != null) return;
    setState(() {
      progress = 0;
      status = null;
    });
    String? message;
    try {
      final file = await widget.download(widget.release, (p) {
        if (mounted && (p == 1 || p - progress! >= .01)) {
          setState(() => progress = p);
        }
      });
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final opened = await _installer.invokeMethod<bool>('install', {
        'path': file.path,
        'version': widget.release.version,
      });
      if (!mounted) return;
      if (opened == true) {
        Navigator.pop(context);
        return;
      }
      message = t(
        'После выдачи разрешения нажмите «Обновиться» ещё раз.',
        'After granting permission, tap Update again.',
      );
    } on FormatException {
      message = t(
        'Ошибка проверки источника, размера или SHA-256. Установка отменена.',
        'Source, size or SHA-256 check failed. Installation stopped.',
      );
    } on PlatformException catch (e) {
      if (e.code == 'invalid') {
        message = t(
          'Не совпадает подпись, пакет или версия приложения.',
          'Signing key, package or version mismatch.',
        );
      }
    } catch (_) {
      // Show a retryable error below the release notes.
    }
    if (mounted) {
      setState(() {
        progress = null;
        status =
            message ??
            t(
              'Не удалось загрузить или открыть APK. Попробуйте ещё раз.',
              'Could not download or open APK. Try again.',
            );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.release;
    final scheme = Theme.of(context).colorScheme;
    final notes = r.notes
        .replaceAll(RegExp(r'^#{1,6} +', multiLine: true), '')
        .trim();
    return PopScope(
      canPop: progress == null,
      child: Dialog(
        backgroundColor: scheme.surfaceContainer,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: scheme.primary.withValues(alpha: .5)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.system_update_rounded,
                    color: scheme.primary,
                    size: 28,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'FIELD COUNTER',
                      style: TextStyle(
                        color: scheme.primary,
                        fontFamily: 'monospace',
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                t('Доступно обновление', 'Update available'),
                style: const TextStyle(
                  fontFamily: 'serif',
                  fontStyle: FontStyle.italic,
                  fontSize: 27,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'v${widget.version} → v${r.version}  ·  ${(r.bytes / 1048576).toStringAsFixed(1)} ${t("МБ", "MB")}',
                style: TextStyle(
                  fontFamily: 'monospace',
                  color: scheme.primary,
                ),
              ),
              if (notes.isNotEmpty) ...[
                const Divider(height: 30),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .23,
                  ),
                  child: Scrollbar(
                    child: SingleChildScrollView(
                      primary: false,
                      child: Text(notes, style: const TextStyle(height: 1.45)),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              if (progress != null) ...[
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 10),
                Text(
                  progress == 1
                      ? t('Проверка APK…', 'Verifying APK…')
                      : '${t("Загрузка", "Downloading")} · ${(progress! * 100).floor()}%',
                  textAlign: TextAlign.center,
                ),
              ] else ...[
                if (status != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(status!),
                  ),
                FilledButton.icon(
                  onPressed: _install,
                  icon: const Icon(Icons.download_rounded),
                  label: Text(t('Обновиться', 'Update')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t('Позже', 'Later')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
