import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oura_ring_app/data/app_state.dart';
import 'package:oura_ring_app/data/journal.dart';
import 'package:oura_ring_app/data/summary.dart';
import 'package:oura_ring_app/screens/activity_screen.dart';
import 'package:oura_ring_app/screens/health_screen.dart';
import 'package:oura_ring_app/screens/progress_screen.dart';
import 'package:oura_ring_app/screens/sleep_screen.dart';
import 'package:oura_ring_app/screens/today_screen.dart';
import 'package:oura_ring_app/ui/theme.dart';

/// Datos de ejemplo con la forma del resumen que calcula el núcleo Rust.
Map<String, dynamic> sampleSummary() {
  final now = DateTime.now();
  final days = [for (var i = 6; i >= 0; i--) ymdOf(now.subtract(Duration(days: i)))];
  final stages = [for (var i = 0; i < 120; i++) [2, 2, 1, 1, 2, 3, 3, 2, 4, 2][i % 10]];
  return {
    'device': {'battery_pct': 76, 'synced': 'hoy', 'synced_hm': '07:42'},
    'vitals': {
      'hrv': {'latest': 48, 'delta_pct': 4},
      'rhr': {'latest': 56, 'delta_pct': -2},
    },
    'nights': [
      for (final d in days)
        {
          'wake_ymd': d,
          'start': '23:10',
          'end': '06:55',
          'in_bed_h': 7.8,
          'hrv_ms': 47,
          'rhr': 55,
          'skin_temp': 34.6,
          'spo2_mean': 96,
          'deep_pct': 18,
          'light_pct': 52,
          'rem_pct': 22,
          'wake_pct': 8,
          'efficiency': 92,
          'stages': stages,
          'staging_source': 'signals',
          'metrics': {'asleep_min': 428, 'sol_min': 12, 'awakenings': 3},
          'series': {'hr': [62, 60, 58, 55, 54, 56, 53, 55, 58, 60]},
          'sleep_score': {'score': 82},
          'breath_rate': 14.2,
        }
    ],
    'activity_daily': {
      for (final d in days)
        d: {'steps': 7400, 'total_kcal': 2350, 'active_kcal': 420, 'distance_m': 5640}
    },
    'activity_profile': {
      days.last: [for (var i = 0; i < 96; i++) (i > 28 && i < 34) ? 3.2 : (i % 7 == 0 ? 0.8 : 0.1)]
    },
  };
}

AppState sampleState() {
  final s = AppState();
  s.hasKey = true;
  s.summary = RingSummary(sampleSummary());
  final now = DateTime.now();
  s.journal = Journal(
    doses: [
      Dose(at: now.subtract(const Duration(days: 12)), mg: 0.5, site: 'Abdomen izquierdo'),
      Dose(at: now.subtract(const Duration(days: 5)), mg: 1.0, site: 'Abdomen derecho', notes: 'Náusea'),
    ],
    weights: [
      WeightEntry(at: now.subtract(const Duration(days: 20)), kg: 98.4),
      WeightEntry(at: now.subtract(const Duration(days: 10)), kg: 96.9),
      WeightEntry(at: now, kg: 95.2),
    ],
    progress: [
      ProgressEntry(id: '1', at: now.subtract(const Duration(days: 30)), photos: {},
          measurements: {'Cintura': 104, 'Cadera': 110}, weightKg: 99),
      ProgressEntry(id: '2', at: now, photos: {},
          measurements: {'Cintura': 99.5, 'Cadera': 107}, weightKg: 95.2),
    ],
  );
  return s;
}

Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0; // 360 dp de ancho: teléfono angosto
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AppScope(
    state: sampleState(),
    child: MaterialApp(theme: buildTheme(), home: Scaffold(body: screen)),
  ));
  await tester.pump();
}

void main() {
  testWidgets('Hoy', (t) async {
    await pumpScreen(t, TodayScreen(onOpenTab: (_) {}));
    expect(find.text('Sueño'), findsWidgets);
    expect(find.text('82'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Sueño', (t) async {
    await pumpScreen(t, const SleepScreen());
    expect(find.text('Fases del sueño'), findsOneWidget);
    expect(find.text('Profundo'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  testWidgets('Actividad', (t) async {
    await pumpScreen(t, const ActivityScreen());
    expect(find.text('7,400'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  testWidgets('Salud', (t) async {
    await pumpScreen(t, const HealthScreen());
    expect(find.text('Wegovy'), findsOneWidget);
    expect(find.text('95.2'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  testWidgets('Progreso', (t) async {
    await pumpScreen(t, const ProgressScreen());
    expect(find.text('Cintura'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  test('Sitio sugerido rota', () {
    final j = sampleState().journal;
    expect(j.suggestedSite, 'Muslo izquierdo');
  });
  test('Periodos activos', () {
    final p = detectActivePeriods([for (var i = 0; i < 96; i++) (i >= 40 && i < 44) ? 3.0 : 0.0]);
    expect(p.length, 1);
    expect(p.first.start, '10:00');
    expect(p.first.minutes, 60);
  });
}
