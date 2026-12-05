import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../data/journal.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Wegovy y peso.
class HealthScreen extends StatelessWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final j = app.journal;
    final t = Theme.of(context).textTheme;
    final next = j.nextDoseAt;
    final now = DateTime.now();
    final daysToDose = next == null
        ? null
        : DateTime(next.year, next.month, next.day)
            .difference(DateTime(now.year, now.month, now.day))
            .inDays;

    final weights = j.weights;
    final first = weights.isEmpty ? null : weights.first;
    final last = weights.isEmpty ? null : weights.last;
    final change = first == null || last == null ? null : last.kg - first.kg;
    final recentWeights =
        weights.length > 30 ? weights.sublist(weights.length - 30) : weights;
    final weekAgo = weights.where((w) => now.difference(w.at).inDays >= 7).toList();
    final weekChange =
        last == null || weekAgo.isEmpty ? null : last.kg - weekAgo.last.kg;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        SectionCard(
          title: 'Wegovy',
          icon: Icons.vaccines_outlined,
          color: AppColors.health,
          trailing: TextButton.icon(
            onPressed: () => showDoseSheet(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Registrar'),
          ),
          child: j.lastDose == null
              ? const EmptyHint('Registra tu dosis para llevar el control semanal, '
                  'la rotación del sitio de inyección y cómo te sientes.')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.health.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(children: [
                      const Icon(Icons.event, color: AppColors.health),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          daysToDose == null
                              ? ''
                              : daysToDose < 0
                                  ? 'Tu dosis estaba programada hace ${-daysToDose} día(s) '
                                      '(${fmtWeekday(next!)} ${fmtShortDate(next)}).'
                                  : daysToDose == 0
                                      ? 'Hoy toca tu dosis. Sitio sugerido: ${j.suggestedSite.toLowerCase()}.'
                                      : 'Próxima dosis el ${fmtWeekday(next!)} ${fmtShortDate(next)} '
                                          '(en $daysToDose día${daysToDose == 1 ? '' : 's'}).',
                          style: t.bodyMedium,
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  MetricGrid([
                    Metric('Dosis actual', fmtNum(j.lastDose!.mg, decimals: 2), unit: 'mg'),
                    Metric('Dosis registradas', '${j.doses.length}'),
                    Metric('Semanas', '${_weeksOn(j)}'),
                  ]),
                ]),
        ),
        if (j.doses.isNotEmpty) ...[
          const SizedBox(height: 12),
          SectionCard(
            title: 'Historial de dosis',
            icon: Icons.history,
            color: AppColors.health,
            child: Column(children: [
              for (final d in j.doses.reversed.take(12))
                Dismissible(
                  key: ValueKey(d),
                  direction: DismissDirection.endToStart,
                  background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 16),
                      child: const Icon(Icons.delete_outline)),
                  onDismissed: (_) => app.remove(j.doses, d),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: AppColors.health.withValues(alpha: 0.15),
                      child: Text(fmtNum(d.mg, decimals: d.mg < 1 ? 2 : 1),
                          style: const TextStyle(fontSize: 11, color: AppColors.health)),
                    ),
                    title: Text('${fmtWeekday(d.at)} ${fmtDate(d.at)} · ${fmtTime(d.at)}'),
                    subtitle: Text([d.site, if (d.notes.isNotEmpty) d.notes].join(' · ')),
                  ),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        SectionCard(
          title: 'Peso',
          icon: Icons.monitor_weight_outlined,
          color: AppColors.progress,
          trailing: TextButton.icon(
            onPressed: () => showWeightSheet(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Anotar'),
          ),
          child: weights.isEmpty
              ? const EmptyHint('Anota tu peso; también se usa para calcular tus calorías.')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  MetricGrid([
                    Metric('Actual', fmtNum(last!.kg, decimals: 1), unit: 'kg',
                        note: fmtShortDate(last.at)),
                    Metric('Cambio total', _signed(change), unit: 'kg',
                        color: (change ?? 0) <= 0 ? AppColors.activity : AppColors.heart,
                        note: 'desde ${fmtShortDate(first!.at)}'),
                    Metric('Últimos 7 días', _signed(weekChange), unit: 'kg'),
                    Metric('IMC', fmtNum(j.bmi, decimals: 1), note: _bmiLabel(j.bmi)),
                  ]),
                  if (recentWeights.length > 1) ...[
                    const SizedBox(height: 16),
                    LineChart(
                      values: [for (final w in recentWeights) w.kg],
                      color: AppColors.progress,
                      labels: [
                        fmtShortDate(recentWeights.first.at),
                        fmtShortDate(recentWeights.last.at),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('Registros', style: t.titleSmall),
                    children: [
                      for (final w in weights.reversed)
                        Dismissible(
                          key: ValueKey(w),
                          direction: DismissDirection.endToStart,
                          background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 16),
                              child: const Icon(Icons.delete_outline)),
                          onDismissed: (_) => app.remove(j.weights, w),
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text('${fmtNum(w.kg, decimals: 1)} kg'),
                            trailing: Text(fmtDate(w.at)),
                          ),
                        ),
                    ],
                  ),
                ]),
        ),
        const SizedBox(height: 12),
        Text(
          'Esta bitácora es para tu seguimiento personal y no sustituye las '
          'indicaciones de tu médico.',
          style: t.bodySmall?.copyWith(color: AppColors.textMuted),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  static int _weeksOn(Journal j) {
    if (j.doses.isEmpty) return 0;
    return DateTime.now().difference(j.doses.first.at).inDays ~/ 7 + 1;
  }

  static String _signed(double? v) =>
      v == null ? '—' : '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)}';

  static String? _bmiLabel(double? b) => b == null
      ? null
      : b < 18.5
          ? 'bajo'
          : b < 25
              ? 'normal'
              : b < 30
                  ? 'sobrepeso'
                  : 'obesidad';
}

Future<void> showDoseSheet(BuildContext context) async {
  final app = AppScope.of(context);
  final j = app.journal;
  var mg = j.lastDose?.mg ?? wegovyDoses.first;
  var site = j.suggestedSite;
  var when = DateTime.now();
  final notes = TextEditingController();
  const symptoms = ['Náusea', 'Sin apetito', 'Cansancio', 'Estreñimiento', 'Me sentí bien'];
  final chosen = <String>{};

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(builder: (c, setSt) {
      final t = Theme.of(c).textTheme;
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Registrar dosis', style: t.titleLarge),
            const SizedBox(height: 16),
            Text('Dosis (mg)', style: t.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final d in wegovyDoses)
                ChoiceChip(
                  label: Text(d < 1 ? d.toStringAsFixed(2) : d.toStringAsFixed(1)),
                  selected: mg == d,
                  onSelected: (_) => setSt(() => mg = d),
                ),
            ]),
            const SizedBox(height: 16),
            Text('Sitio de inyección', style: t.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in injectionSites)
                ChoiceChip(
                  label: Text(s),
                  selected: site == s,
                  avatar: s == j.suggestedSite ? const Icon(Icons.star, size: 16) : null,
                  onSelected: (_) => setSt(() => site = s),
                ),
            ]),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(
                  context: c,
                  initialDate: when,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (d == null || !c.mounted) return;
                final tm = await showTimePicker(
                    context: c, initialTime: TimeOfDay.fromDateTime(when));
                setSt(() => when = DateTime(
                    d.year, d.month, d.day, tm?.hour ?? when.hour, tm?.minute ?? when.minute));
              },
              icon: const Icon(Icons.event),
              label: Text('${fmtDate(when)} · ${fmtTime(when)}'),
            ),
            const SizedBox(height: 16),
            Text('¿Cómo te sientes?', style: t.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in symptoms)
                FilterChip(
                  label: Text(s),
                  selected: chosen.contains(s),
                  onSelected: (v) => setSt(() => v ? chosen.add(s) : chosen.remove(s)),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: notes,
              decoration: const InputDecoration(labelText: 'Notas (opcional)'),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  await app.addDose(Dose(
                    at: when,
                    mg: mg,
                    site: site,
                    notes: [...chosen, if (notes.text.trim().isNotEmpty) notes.text.trim()]
                        .join(', '),
                  ));
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Guardar'),
              ),
            ),
          ]),
        ),
      );
    }),
  );
}

Future<void> showWeightSheet(BuildContext context) async {
  final app = AppScope.of(context);
  final ctrl = TextEditingController(
      text: app.journal.latestWeight?.toStringAsFixed(1) ?? '');
  var when = DateTime.now();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(builder: (c, setSt) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Anotar peso', style: Theme.of(c).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: const InputDecoration(labelText: 'Peso', suffixText: 'kg'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final d = await showDatePicker(
                  context: c, initialDate: when, firstDate: DateTime(2020), lastDate: DateTime.now());
              if (d != null) setSt(() => when = DateTime(d.year, d.month, d.day, when.hour, when.minute));
            },
            icon: const Icon(Icons.event),
            label: Text(fmtDate(when)),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () async {
                final kg = double.tryParse(ctrl.text.replaceAll(',', '.'));
                if (kg == null || kg < 20 || kg > 400) return;
                await app.addWeight(WeightEntry(at: when, kg: kg));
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
