import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../data/journal.dart';
import '../data/summary.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  int dayOffset = 0; // 0 = hoy, 1 = ayer…

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.summary;
    final j = app.journal;
    final t = Theme.of(context).textTheme;

    final day = DateTime.now().subtract(Duration(days: dayOffset));
    final ymd = ymdOf(day);
    final act = s?.activityDaily[ymd];
    final profile = s?.profileFor(ymd);
    final periods = profile == null ? <ActivePeriod>[] : detectActivePeriods(profile);
    final workouts = j.workouts
        .where((w) => ymdOf(w.at) == ymd)
        .toList()
        .reversed
        .toList();
    final workoutKcal = workouts.fold<int>(0, (a, w) => a + w.kcal);

    final week = [
      for (var i = 6; i >= 0; i--) DateTime.now().subtract(Duration(days: i)),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Row(children: [
          IconButton(
            onPressed: () => setState(() => dayOffset++),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              dayOffset == 0
                  ? 'Hoy'
                  : dayOffset == 1
                      ? 'Ayer'
                      : '${fmtWeekday(day)} ${fmtShortDate(day)}',
              textAlign: TextAlign.center,
              style: t.titleMedium,
            ),
          ),
          IconButton(
            onPressed: dayOffset > 0 ? () => setState(() => dayOffset--) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              ScoreRing(
                value: act == null ? null : act.steps / j.profile.stepGoal,
                center: act == null ? null : fmtNum(act.steps),
                color: AppColors.activity,
                label: 'Pasos\nmeta ${fmtNum(j.profile.stepGoal)}',
                size: 110,
              ),
              ScoreRing(
                value: act == null ? null : act.activeKcal / j.profile.activeKcalGoal,
                center: act == null ? null : fmtNum(act.activeKcal),
                color: AppColors.heart,
                label: 'kcal activas\nmeta ${j.profile.activeKcalGoal}',
                size: 110,
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Resumen del día',
          icon: Icons.local_fire_department_outlined,
          color: AppColors.heart,
          child: act == null
              ? const EmptyHint('Sin datos del anillo para este día.')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  MetricGrid([
                    Metric('Calorías totales', fmtNum(act.totalKcal), unit: 'kcal'),
                    Metric('Activas', fmtNum(act.activeKcal), unit: 'kcal'),
                    Metric('Distancia', act.distanceKm.toStringAsFixed(2), unit: 'km'),
                  ]),
                  if (workoutKcal > 0) ...[
                    const SizedBox(height: 10),
                    Text('Tus entrenamientos registrados suman $workoutKcal kcal '
                        '(ya incluidas en el movimiento que mide el anillo).',
                        style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
                  ],
                  const SizedBox(height: 10),
                  Text(
                      'Las calorías se estiman con tu movimiento, peso, edad y sexo '
                      '(configúralos en Ajustes para más precisión).',
                      style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
                ]),
        ),
        if (profile != null) ...[
          const SizedBox(height: 12),
          SectionCard(
            title: 'Movimiento durante el día',
            icon: Icons.show_chart,
            color: AppColors.activity,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              BarChart(
                values: [
                  for (var h = 0; h < 24; h++)
                    profile.sublist(h * 4, h * 4 + 4).reduce((a, b) => a + b) / 4,
                ],
                labels: const ['0 h', '6 h', '12 h', '18 h', '24 h'],
                color: AppColors.activity,
                highlightLast: false,
                height: 100,
              ),
              const SizedBox(height: 14),
              Text('Actividad detectada', style: t.titleSmall),
              const SizedBox(height: 6),
              if (periods.isEmpty)
                const EmptyHint('No hubo periodos de 30 min o más de movimiento.')
              else
                for (final p in periods)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: CircleAvatar(
                      backgroundColor: AppColors.activity.withValues(alpha: 0.15),
                      child: const Icon(Icons.directions_run, color: AppColors.activity),
                    ),
                    title: Text('${p.start} – ${p.end}'),
                    subtitle: Text('${p.minutes} min · intensidad ${p.intensity.toLowerCase()}'),
                  ),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        SectionCard(
          title: 'Entrenamientos',
          icon: Icons.fitness_center,
          color: AppColors.activity,
          trailing: TextButton.icon(
            onPressed: () => showWorkoutSheet(context, day),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Agregar'),
          ),
          child: workouts.isEmpty
              ? const EmptyHint('Registra pesas, natación u otro ejercicio que el anillo no detecte bien.')
              : Column(children: [
                  for (final w in workouts)
                    Dismissible(
                      key: ValueKey(w),
                      direction: DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 16),
                          child: const Icon(Icons.delete_outline)),
                      onDismissed: (_) => app.remove(j.workouts, w),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: AppColors.activity.withValues(alpha: 0.15),
                          child: Icon(_workoutIcon(w.type), color: AppColors.activity),
                        ),
                        title: Text(w.type),
                        subtitle: Text('${fmtTime(w.at)} · ${w.minutes} min'),
                        trailing: Text('${w.kcal} kcal'),
                      ),
                    ),
                ]),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Últimos 7 días',
          icon: Icons.calendar_view_week,
          color: AppColors.activity,
          child: Column(children: [
            BarChart(
              values: [
                for (final d in week) (s?.activityDaily[ymdOf(d)]?.steps ?? 0).toDouble()
              ],
              labels: [for (final d in week) fmtWeekday(d)],
              color: AppColors.activity,
              goal: j.profile.stepGoal.toDouble(),
            ),
            const SizedBox(height: 12),
            MetricGrid([
              Metric('Promedio', fmtNum(_avg([
                for (final d in week) s?.activityDaily[ymdOf(d)]?.steps
              ])), unit: 'pasos'),
              Metric('kcal/día', fmtNum(_avg([
                for (final d in week) s?.activityDaily[ymdOf(d)]?.totalKcal
              ]))),
              Metric('Días con meta', '${week.where((d) => (s?.activityDaily[ymdOf(d)]?.steps ?? 0) >= j.profile.stepGoal).length}/7'),
            ]),
          ]),
        ),
      ],
    );
  }

  static double? _avg(List<int?> xs) {
    final v = xs.whereType<int>().where((x) => x > 0).toList();
    return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  }
}

IconData _workoutIcon(String type) => switch (type) {
      'Caminar' => Icons.directions_walk,
      'Correr' => Icons.directions_run,
      'Bicicleta' => Icons.directions_bike,
      'Natación' => Icons.pool,
      'Yoga' => Icons.self_improvement,
      'Fútbol' => Icons.sports_soccer,
      _ => Icons.fitness_center,
    };

Future<void> showWorkoutSheet(BuildContext context, DateTime day) async {
  final app = AppScope.of(context);
  var type = workoutTypes.keys.first;
  final minutes = TextEditingController(text: '30');
  var time = TimeOfDay.now();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(builder: (c, setSt) {
      final weight = app.journal.latestWeight ?? 75;
      final m = int.tryParse(minutes.text) ?? 0;
      final kcal = (workoutTypes[type]! * weight * m / 60).round();
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Nuevo entrenamiento', style: Theme.of(c).textTheme.titleLarge),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in workoutTypes.keys)
              ChoiceChip(
                label: Text(k),
                avatar: Icon(_workoutIcon(k), size: 18),
                selected: k == type,
                onSelected: (_) => setSt(() => type = k),
              ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: TextField(
                controller: minutes,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Minutos'),
                onChanged: (_) => setSt(() {}),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final p = await showTimePicker(context: c, initialTime: time);
                  if (p != null) setSt(() => time = p);
                },
                icon: const Icon(Icons.schedule),
                label: Text(time.format(c)),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Text('≈ $kcal kcal (según tu peso de ${weight.toStringAsFixed(1)} kg)',
              style: const TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: m <= 0
                  ? null
                  : () async {
                      await app.addWorkout(Workout(
                        at: DateTime(day.year, day.month, day.day, time.hour, time.minute),
                        type: type,
                        minutes: m,
                        kcal: kcal,
                      ));
                      if (c.mounted) Navigator.pop(c);
                    },
              child: const Text('Guardar'),
            ),
          ),
        ]),
      );
    }),
  );
}
