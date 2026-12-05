import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/summary.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class SleepScreen extends StatefulWidget {
  const SleepScreen({super.key});

  @override
  State<SleepScreen> createState() => _SleepScreenState();
}

class _SleepScreenState extends State<SleepScreen> {
  int? selected; // índice en la lista de noches (null = la última)

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nights = app.summary?.nights ?? const <Night>[];
    final t = Theme.of(context).textTheme;
    final goal = app.journal.profile.sleepGoalH;

    if (nights.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: const [
        SectionCard(
          title: 'Sueño',
          icon: Icons.bedtime_outlined,
          color: AppColors.sleep,
          child: EmptyHint(
              'Todavía no hay noches. Duerme con el anillo y sincroniza por la mañana.'),
        ),
      ]);
    }

    final idx = (selected ?? nights.length - 1).clamp(0, nights.length - 1);
    final n = nights[idx];
    final score = n.score(goal);
    final recent = nights.length > 7 ? nights.sublist(nights.length - 7) : nights;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _NightPicker(
          nights: nights,
          index: idx,
          onChanged: (i) => setState(() => selected = i),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(children: [
              ScoreRing(
                value: score == null ? null : score / 100,
                center: score?.toString(),
                color: AppColors.sleep,
                label: _scoreLabel(score),
                size: 110,
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Metric('Tiempo dormido', fmtHours(n.asleepH)),
                  const SizedBox(height: 12),
                  Metric('En cama', fmtHours(n.inBedH), note: '${n.start} – ${n.end}'),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Fases del sueño',
          icon: Icons.stacked_bar_chart,
          color: AppColors.sleep,
          child: n.stages.isEmpty
              ? const EmptyHint('Esta noche no tiene fases calculadas.')
              : Column(children: [
                  Hypnogram(stages: n.stages, start: n.start, end: n.end),
                  const SizedBox(height: 18),
                  for (final p in [
                    ('Profundo', n.deepPct, AppColors.deep,
                        'Recuperación física y del sistema inmune.'),
                    ('REM', n.remPct, AppColors.rem, 'Memoria, aprendizaje y emociones.'),
                    ('Ligero', n.lightPct, AppColors.light,
                        'Transición; ocupa la mayor parte de la noche.'),
                    ('Despierto', n.wakePct, AppColors.awake,
                        'Despertares breves; es normal tener algunos.'),
                  ])
                    _StageRow(
                        name: p.$1,
                        pct: p.$2,
                        hours: n.stageHours(p.$2),
                        color: p.$3,
                        hint: p.$4),
                  if (n.stagingSource == 'signals')
                    const EmptyHint(
                        'Fases estimadas en el teléfono a partir del pulso, la HRV y el movimiento.'),
                ]),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Detalles de la noche',
          icon: Icons.insights,
          color: AppColors.sleep,
          child: MetricGrid([
            Metric('Eficiencia', fmtNum(n.efficiency), unit: '%'),
            Metric('Tardaste en dormir', fmtNum(n.latencyMin), unit: 'min'),
            Metric('Despertares', fmtNum(n.awakenings)),
            Metric('HRV', fmtNum(n.hrv), unit: 'ms'),
            Metric('Pulso más bajo', fmtNum(n.rhr), unit: 'lpm'),
            Metric('SpO2', fmtNum(n.spo2), unit: '%'),
            Metric('Temp. piel', fmtNum(n.skinTemp, decimals: 1), unit: '°C'),
            Metric('Respiración', fmtNum(n.breathRate, decimals: 1), unit: 'rpm'),
          ]),
        ),
        if (n.hrSeries.length > 2) ...[
          const SizedBox(height: 12),
          SectionCard(
            title: 'Pulso durante la noche',
            icon: Icons.monitor_heart_outlined,
            color: AppColors.heart,
            child: LineChart(
              values: n.hrSeries,
              color: AppColors.heart,
              showDots: false,
              labels: [n.start, n.end],
            ),
          ),
        ],
        const SizedBox(height: 12),
        SectionCard(
          title: 'Últimas noches',
          icon: Icons.calendar_view_week,
          color: AppColors.sleep,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            BarChart(
              values: [for (final x in recent) x.asleepH ?? 0],
              labels: [for (final x in recent) _dayLabel(x.wakeYmd)],
              color: AppColors.sleep,
              goal: goal,
            ),
            const SizedBox(height: 8),
            Text('Línea punteada: tu meta de ${fmtHours(goal)}',
                style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
          ]),
        ),
      ],
    );
  }

  static String _scoreLabel(int? s) => s == null
      ? 'Sin puntaje'
      : s >= 85
          ? 'Excelente'
          : s >= 70
              ? 'Bien'
              : s >= 60
                  ? 'Regular'
                  : 'Atención';

  static String _dayLabel(String? ymd) {
    final d = ymd == null ? null : DateTime.tryParse(ymd);
    return d == null ? '' : fmtWeekday(d);
  }
}

class _NightPicker extends StatelessWidget {
  const _NightPicker({required this.nights, required this.index, required this.onChanged});
  final List<Night> nights;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final d = DateTime.tryParse(nights[index].wakeYmd ?? '');
    return Row(children: [
      IconButton(
        onPressed: index > 0 ? () => onChanged(index - 1) : null,
        icon: const Icon(Icons.chevron_left),
      ),
      Expanded(
        child: Column(children: [
          Text(d == null ? 'Noche' : '${fmtWeekday(d)} ${fmtDate(d)}',
              style: t.titleMedium),
          Text(index == nights.length - 1 ? 'Última noche' : 'Despertaste este día',
              style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
        ]),
      ),
      IconButton(
        onPressed: index < nights.length - 1 ? () => onChanged(index + 1) : null,
        icon: const Icon(Icons.chevron_right),
      ),
    ]);
  }
}

class _StageRow extends StatelessWidget {
  const _StageRow({
    required this.name,
    required this.pct,
    required this.hours,
    required this.color,
    required this.hint,
  });
  final String name;
  final double? pct;
  final double? hours;
  final Color color;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Container(
            width: 10,
            height: 36,
            decoration:
                BoxDecoration(color: color, borderRadius: BorderRadius.circular(5))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: t.titleSmall),
            Text(hint, style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(fmtHours(hours), style: t.titleSmall),
          Text('${fmtNum(pct)} %', style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
        ]),
      ]),
    );
  }
}
