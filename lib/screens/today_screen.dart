import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/summary.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key, required this.onOpenTab});

  /// Abre otra pestaña (1 sueño, 2 actividad, 3 salud).
  final void Function(int) onOpenTab;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.summary;
    final j = app.journal;
    final today = ymdOf(DateTime.now());
    final night = s?.nightFor(today) ?? s?.nightFor(null);
    final act = s?.activityDaily[today];
    final sleepScore = night?.score(j.profile.sleepGoalH);
    final steps = act?.steps;
    final next = j.nextDoseAt;
    final daysToDose = next == null
        ? null
        : DateTime(next.year, next.month, next.day)
            .difference(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day))
            .inDays;

    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Buenos días'
        : hour < 19
            ? 'Buenas tardes'
            : 'Buenas noches';
    final t = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () async {
        if (app.hasKey) {
          final msg = await app.sync();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
          }
        } else {
          await app.refresh();
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(greeting, style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
          Text('${fmtWeekday(DateTime.now())} ${fmtDate(DateTime.now())}',
              style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
          const SizedBox(height: 16),
          _RingStatus(),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  GestureDetector(
                    onTap: () => onOpenTab(1),
                    child: ScoreRing(
                      value: sleepScore == null ? null : sleepScore / 100,
                      center: sleepScore?.toString(),
                      color: AppColors.sleep,
                      label: 'Sueño',
                      size: 84,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => onOpenTab(2),
                    child: ScoreRing(
                      value: steps == null ? null : steps / j.profile.stepGoal,
                      center: steps == null ? null : _compact(steps),
                      color: AppColors.activity,
                      label: 'Pasos',
                      size: 84,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => onOpenTab(3),
                    child: ScoreRing(
                      value: daysToDose == null
                          ? null
                          : 1 - (daysToDose.clamp(0, j.profile.wegovyIntervalDays) /
                              j.profile.wegovyIntervalDays),
                      center: daysToDose == null
                          ? null
                          : daysToDose <= 0
                              ? 'Hoy'
                              : '${daysToDose}d',
                      color: AppColors.health,
                      label: 'Wegovy',
                      size: 84,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Anoche',
            icon: Icons.bedtime_outlined,
            color: AppColors.sleep,
            onTap: () => onOpenTab(1),
            child: night == null
                ? const EmptyHint('Sincroniza por la mañana para ver tu noche.')
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    MetricGrid([
                      Metric('Dormiste', fmtHours(night.asleepH)),
                      Metric('Horario', '${night.start}–${night.end}'),
                      Metric('Profundo', fmtHours(night.stageHours(night.deepPct))),
                    ]),
                    if (night.hasStages) ...[
                      const SizedBox(height: 14),
                      StageBar(parts: [
                        ('Profundo', night.deepPct, AppColors.deep),
                        ('Ligero', night.lightPct, AppColors.light),
                        ('REM', night.remPct, AppColors.rem),
                        ('Despierto', night.wakePct, AppColors.awake),
                      ]),
                    ],
                  ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Actividad de hoy',
            icon: Icons.directions_walk,
            color: AppColors.activity,
            onTap: () => onOpenTab(2),
            child: act == null
                ? const EmptyHint('Aún no hay actividad de hoy. Sincroniza para actualizar.')
                : MetricGrid([
                    Metric('Pasos', fmtNum(act.steps)),
                    Metric('Calorías', fmtNum(act.totalKcal), unit: 'kcal',
                        note: '${fmtNum(act.activeKcal)} activas'),
                    Metric('Distancia', act.distanceKm.toStringAsFixed(1), unit: 'km'),
                  ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Tu cuerpo',
            icon: Icons.favorite_outline,
            color: AppColors.heart,
            child: MetricGrid([
              Metric('HRV', fmtNum(night?.hrv ?? _num(s?.vitals['hrv'])), unit: 'ms'),
              Metric('Pulso reposo', fmtNum(night?.rhr ?? _num(s?.vitals['rhr'])),
                  unit: 'lpm'),
              Metric('Temp. piel', fmtNum(night?.skinTemp, decimals: 1), unit: '°C'),
              Metric('SpO2', fmtNum(night?.spo2), unit: '%'),
              Metric('Peso', fmtNum(j.latestWeight, decimals: 1), unit: 'kg'),
              Metric('IMC', fmtNum(j.bmi, decimals: 1)),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Wegovy',
            icon: Icons.vaccines_outlined,
            color: AppColors.health,
            onTap: () => onOpenTab(3),
            child: j.lastDose == null
                ? const EmptyHint('Registra tu primera dosis en Salud.')
                : MetricGrid([
                    Metric('Dosis actual', fmtNum(j.lastDose!.mg, decimals: 2), unit: 'mg'),
                    Metric('Próxima', next == null ? '—' : fmtShortDate(next),
                        note: next == null ? null : fmtWeekday(next)),
                    Metric('Sitio sugerido', j.suggestedSite.split(' ').first,
                        note: j.suggestedSite.split(' ').skip(1).join(' ')),
                  ]),
          ),
        ],
      ),
    );
  }

  static double? _num(Object? trend) =>
      trend is Map ? (trend['latest'] as num?)?.toDouble() : null;

  static String _compact(int v) =>
      v >= 1000 ? '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)}k' : '$v';
}

/// Estado del anillo y botón para sincronizar o emparejar.
class _RingStatus extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final s = app.summary;

    Future<void> act(Future<String> Function() f) async {
      final msg = await f();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: app.busy
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(app.status, style: t.bodyMedium),
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
              ])
            : Row(children: [
                Icon(app.hasKey ? Icons.circle_outlined : Icons.link_off,
                    color: app.hasKey ? AppColors.activity : AppColors.textMuted),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(app.hasKey ? 'Anillo conectado' : 'Sin anillo', style: t.titleSmall),
                    Text(
                      app.hasKey
                          ? [
                              if (s?.batteryPct != null) 'Batería ${s!.batteryPct} %',
                              if (s?.lastSync != null) 'Sincronizado ${s!.lastSync}',
                            ].join(' · ')
                          : 'Restablece el anillo y emparéjalo',
                      style: t.bodySmall?.copyWith(color: AppColors.textMuted),
                    ),
                  ]),
                ),
                if (app.hasKey)
                  FilledButton.tonalIcon(
                    onPressed: () => act(app.sync),
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Sincronizar'),
                  )
                else
                  FilledButton(
                    onPressed: () => _confirmPair(context, () => act(app.pair)),
                    child: const Text('Emparejar'),
                  ),
              ]),
      ),
    );
  }

  Future<void> _confirmPair(BuildContext context, VoidCallback go) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Emparejar el anillo'),
        content: const Text(
          'Solo funciona con un anillo restablecido de fábrica (luz azul '
          'parpadeando en el cargador).\n\n'
          'Después de esto, no lo configures en la app de Oura: instalaría '
          'su propia clave y esta app perdería el acceso.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Emparejar')),
        ],
      ),
    );
    if (ok == true) go();
  }
}
