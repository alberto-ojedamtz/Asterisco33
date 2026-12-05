import 'package:flutter/material.dart';

import 'data/app_state.dart';
import 'screens/activity_screen.dart';
import 'screens/health_screen.dart';
import 'screens/progress_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sleep_screen.dart';
import 'screens/today_screen.dart';
import 'src/rust/frb_generated.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  final state = AppState();
  await state.init();
  runApp(AppScope(state: state, child: const MiAnilloApp()));
}

class MiAnilloApp extends StatelessWidget {
  const MiAnilloApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mi anillo',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;

  static const titles = ['Hoy', 'Sueño', 'Actividad', 'Salud', 'Progreso'];

  @override
  Widget build(BuildContext context) {
    final screens = [
      TodayScreen(onOpenTab: (i) => setState(() => tab = i)),
      const SleepScreen(),
      const ActivityScreen(),
      const HealthScreen(),
      const ProgressScreen(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[tab]),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Ajustes',
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: IndexedStack(index: tab, children: screens),
      floatingActionButton: switch (tab) {
        2 => FloatingActionButton.extended(
            onPressed: () => showWorkoutSheet(context, DateTime.now()),
            icon: const Icon(Icons.add),
            label: const Text('Entrenamiento'),
            backgroundColor: AppColors.activity,
            foregroundColor: AppColors.background,
          ),
        3 => FloatingActionButton.extended(
            onPressed: () => _healthMenu(context),
            icon: const Icon(Icons.add),
            label: const Text('Registrar'),
            backgroundColor: AppColors.health,
            foregroundColor: AppColors.background,
          ),
        4 => FloatingActionButton.extended(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const ProgressEditor())),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Nuevo registro'),
            backgroundColor: AppColors.progress,
            foregroundColor: AppColors.background,
          ),
        _ => null,
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.wb_sunny_outlined), selectedIcon: Icon(Icons.wb_sunny), label: 'Hoy'),
          NavigationDestination(
              icon: Icon(Icons.bedtime_outlined), selectedIcon: Icon(Icons.bedtime), label: 'Sueño'),
          NavigationDestination(
              icon: Icon(Icons.directions_walk_outlined),
              selectedIcon: Icon(Icons.directions_walk),
              label: 'Actividad'),
          NavigationDestination(
              icon: Icon(Icons.favorite_outline), selectedIcon: Icon(Icons.favorite), label: 'Salud'),
          NavigationDestination(
              icon: Icon(Icons.photo_library_outlined),
              selectedIcon: Icon(Icons.photo_library),
              label: 'Progreso'),
        ],
      ),
    );
  }

  void _healthMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.vaccines_outlined, color: AppColors.health),
            title: const Text('Dosis de Wegovy'),
            onTap: () {
              Navigator.pop(c);
              showDoseSheet(context);
            },
          ),
          ListTile(
            leading: const Icon(Icons.monitor_weight_outlined, color: AppColors.progress),
            title: const Text('Peso'),
            onTap: () {
              Navigator.pop(c);
              showWeightSheet(context);
            },
          ),
        ]),
      ),
    );
  }
}
