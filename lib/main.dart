import 'dart:io';

import 'update_reminder.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'database.dart';
import 'model.dart';
import 'day.dart';
import 'statistics.dart';
import 'settings.dart';
import 'library.dart';

final _messages = GlobalKey<ScaffoldMessengerState>();
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final db = await FieldDatabase.open();
    final store = await db.readStore();
    void save() {
      db.persist(store).catchError((Object error) {
        _messages.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              store.english
                  ? 'Save failed. Check free space.'
                  : 'Не удалось сохранить данные. Проверьте свободное место.',
            ),
            action: SnackBarAction(
              label: store.english ? 'Retry' : 'Повторить',
              onPressed: save,
            ),
            duration: const Duration(days: 1),
          ),
        );
      });
    }

    store.addListener(save);
    runApp(FieldCounter(store: store));
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Не удалось открыть базу. Данные не перезаписаны. Проверьте свободное место и перезапустите приложение.',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FieldCounter extends StatelessWidget {
  const FieldCounter({super.key, required this.store});
  final Store store;
  @override
  Widget build(BuildContext context) {
    const amber = Color(0xffffb65c),
        bg = Color(0xff181613),
        ink = Color(0xfffff5e3),
        surface = Color(0xff231f1a);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: amber,
          brightness: Brightness.dark,
        ).copyWith(
          primary: amber,
          onPrimary: const Color(0xff281904),
          surface: bg,
          onSurface: ink,
          surfaceContainer: surface,
          outlineVariant: const Color(0xff423a31),
        );
    final theme = ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: ink,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: bg,
        indicatorColor: amber.withValues(alpha: .12),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? amber
                : const Color(0xffb6ab98),
          ),
        ),
      ),
    );
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        scaffoldMessengerKey: _messages,
        debugShowCheckedModeBanner: false,
        title: 'Field Counter',
        theme: theme,
        locale: Locale(store.english ? 'en' : 'ru'),
        supportedLocales: const [Locale('ru'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Home(store: store),
      ),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key, required this.store});
  final Store store;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int index = 0;
  late String day;
  late final AppLifecycleListener listener;
  late final Timer timer;
  final reminder = UpdateReminder();
  void onResume() {
    checkDay();
    if (mounted && Platform.isAndroid) reminder.check(context, widget.store);
  }

  void checkDay() {
    if (mounted && day != widget.store.today) {
      setState(() => day = widget.store.today);
    }
  }

  @override
  void initState() {
    super.initState();
    day = widget.store.today;
    listener = AppLifecycleListener(onResume: onResume);
    timer = Timer.periodic(const Duration(seconds: 5), (_) => checkDay());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      onResume();
    });
  }

  @override
  void dispose() {
    timer.cancel();
    listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store, en = s.english;
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '/// ',
                style: TextStyle(
                  color: Color(0xffffb65c),
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                'Field Counter',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: en ? 'Settings' : 'Настройки',
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsPage(store: s)),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          key: ValueKey(day),
          index: index,
          children: [
            DayPage(store: s, library: () => setState(() => index = 1)),
            LibraryPage(
              active: index == 1,
              store: s,
              onToday: () => setState(() => index = 0),
            ),
            StatisticsPage(store: s),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.today_outlined),
            label: en ? 'Day' : 'День',
          ),
          NavigationDestination(
            icon: const Icon(Icons.folder_outlined),
            label: en ? 'Library' : 'Библиотека',
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart),
            label: en ? 'Stats' : 'Итоги',
          ),
        ],
      ),
    );
  }
}
