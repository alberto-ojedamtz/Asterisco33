import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Anillo de progreso con un número al centro.
class ScoreRing extends StatelessWidget {
  const ScoreRing({
    super.key,
    required this.value,
    required this.color,
    required this.label,
    this.center,
    this.size = 96,
  });

  /// 0..1, o null si no hay dato.
  final double? value;
  final Color color;
  final String label;
  final String? center;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(value?.clamp(0, 1).toDouble(), color),
            child: Center(
              child: Text(center ?? '—',
                  style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: size + 12,
          child: Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: t.labelLarge?.copyWith(color: AppColors.textMuted)),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);
  final double? value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.09;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final track = Paint()
      ..color = color.withValues(alpha: 0.15)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(r, 0, math.pi * 2, false, track);
    if (value == null || value == 0) return;
    final p = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [color.withValues(alpha: 0.6), color],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value!, false, p);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}

/// Tarjeta con título, icono y contenido.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.color,
    this.trailing,
    this.onTap,
  });

  final String title;
  final Widget child;
  final IconData? icon;
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: color ?? AppColors.textMuted),
                  const SizedBox(width: 8),
                ],
                Expanded(
                    child: Text(title,
                        style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ?trailing,
                if (onTap != null)
                  const Icon(Icons.chevron_right, color: AppColors.textMuted),
              ]),
              const SizedBox(height: 14),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Un número grande con su etiqueta y unidad.
class Metric extends StatelessWidget {
  const Metric(this.label, this.value, {super.key, this.unit = '', this.note, this.color});
  final String label;
  final String value;
  final String unit;
  final String? note;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: t.labelMedium?.copyWith(color: AppColors.textMuted)),
        const SizedBox(height: 2),
        Text.rich(TextSpan(children: [
          TextSpan(
              text: value,
              style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: color)),
          if (unit.isNotEmpty)
            TextSpan(text: ' $unit', style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
        ])),
        if (note != null)
          Text(note!, style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
      ],
    );
  }
}

/// Rejilla de métricas en dos o tres columnas.
class MetricGrid extends StatelessWidget {
  const MetricGrid(this.children, {super.key, this.columns = 3});
  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - 12 * (columns - 1)) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 16,
        children: [for (final m in children) SizedBox(width: w, child: m)],
      );
    });
  }
}

/// Gráfica de barras simple (por ejemplo, pasos por día).
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.color,
    this.goal,
    this.height = 140,
    this.highlightLast = true,
  });

  final List<double> values;
  final List<String> labels;
  final Color color;
  final double? goal;
  final double height;
  final bool highlightLast;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(children: [
      SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _BarPainter(values, color, goal, highlightLast)),
      ),
      const SizedBox(height: 6),
      if (labels.length == values.length)
        Row(children: [
          for (final l in labels)
            Expanded(
              child: Text(l,
                  textAlign: TextAlign.center,
                  style: t.labelSmall?.copyWith(color: AppColors.textMuted)),
            ),
        ])
      else
        // Pocas etiquetas repartidas a lo ancho (por ejemplo, horas del día).
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final l in labels)
            Text(l, style: t.labelSmall?.copyWith(color: AppColors.textMuted)),
        ]),
    ]);
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.values, this.color, this.goal, this.highlightLast);
  final List<double> values;
  final Color color;
  final double? goal;
  final bool highlightLast;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxV = [...values, goal ?? 0].reduce(math.max);
    if (maxV <= 0) return;
    final slot = size.width / values.length;
    final barW = slot * 0.55;
    for (var i = 0; i < values.length; i++) {
      final h = size.height * (values[i] / maxV);
      final x = slot * i + (slot - barW) / 2;
      final last = highlightLast && i == values.length - 1;
      final p = Paint()..color = last ? color : color.withValues(alpha: 0.45);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, size.height - h, barW, h), Radius.circular(barW / 3)),
        p,
      );
    }
    if (goal != null && goal! > 0) {
      final y = size.height * (1 - goal! / maxV);
      final dash = Paint()
        ..color = AppColors.textMuted
        ..strokeWidth = 1;
      for (double x = 0; x < size.width; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(x + 4, y), dash);
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => true;
}

/// Gráfica de línea (peso, pulso). Los valores null se omiten.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.values,
    required this.color,
    this.height = 140,
    this.labels = const [],
    this.showDots = true,
  });

  final List<double?> values;
  final Color color;
  final double height;
  final List<String> labels;
  final bool showDots;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final vals = values.whereType<double>();
    return Column(children: [
      Row(children: [
        Expanded(
          child: SizedBox(
            height: height,
            child: CustomPaint(painter: _LinePainter(values, color, showDots)),
          ),
        ),
        if (vals.isNotEmpty)
          SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_fmt(vals.reduce(math.max)),
                      style: t.labelSmall?.copyWith(color: AppColors.textMuted)),
                  Text(_fmt(vals.reduce(math.min)),
                      style: t.labelSmall?.copyWith(color: AppColors.textMuted)),
                ],
              ),
            ),
          ),
      ]),
      if (labels.isNotEmpty) ...[
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final l in labels)
              Text(l, style: t.labelSmall?.copyWith(color: AppColors.textMuted)),
          ],
        ),
      ],
    ]);
  }

  static String _fmt(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color, this.showDots);
  final List<double?> values;
  final Color color;
  final bool showDots;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = <Offset>[];
    final vals = values.whereType<double>().toList();
    if (vals.isEmpty) return;
    var lo = vals.reduce(math.min);
    var hi = vals.reduce(math.max);
    if (hi - lo < 1e-6) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.1;
    lo -= pad;
    hi += pad;
    final n = values.length;
    for (var i = 0; i < n; i++) {
      final v = values[i];
      if (v == null) continue;
      final x = n == 1 ? size.width / 2 : size.width * i / (n - 1);
      final y = size.height * (1 - (v - lo) / (hi - lo));
      pts.add(Offset(x, y));
    }
    if (pts.length > 1) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      final fill = Path.from(path)
        ..lineTo(pts.last.dx, size.height)
        ..lineTo(pts.first.dx, size.height)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.3), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (showDots) {
      for (final p in pts) {
        canvas.drawCircle(p, 3.5, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => true;
}

/// Hipnograma: una fila por fase, de despierto (arriba) a profundo (abajo).
class Hypnogram extends StatelessWidget {
  const Hypnogram({super.key, required this.stages, this.start, this.end, this.height = 120});
  final List<int> stages; // 1 profundo, 2 ligero, 3 REM, 4 despierto
  final String? start;
  final String? end;
  final double height;

  static const stageColors = {
    4: AppColors.awake,
    3: AppColors.rem,
    2: AppColors.light,
    1: AppColors.deep,
  };
  static const stageNames = {4: 'Despierto', 3: 'REM', 2: 'Ligero', 1: 'Profundo'};

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: height,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in [4, 3, 2, 1])
                Text(stageNames[s]!,
                    style: t.labelSmall?.copyWith(color: AppColors.textMuted)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: height,
            child: CustomPaint(painter: _HypnoPainter(stages)),
          ),
        ),
      ]),
      if (start != null && end != null)
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 64),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(start!, style: t.labelSmall?.copyWith(color: AppColors.textMuted)),
              Text(end!, style: t.labelSmall?.copyWith(color: AppColors.textMuted)),
            ],
          ),
        ),
    ]);
  }
}

class _HypnoPainter extends CustomPainter {
  _HypnoPainter(this.stages);
  final List<int> stages;

  @override
  void paint(Canvas canvas, Size size) {
    if (stages.isEmpty) return;
    final rowH = size.height / 4;
    double rowY(int s) => (4 - s) * rowH; // 4 arriba, 1 abajo
    final w = size.width / stages.length;
    var i = 0;
    while (i < stages.length) {
      final s = stages[i];
      var j = i;
      while (j < stages.length && stages[j] == s) {
        j++;
      }
      if (s >= 1 && s <= 4) {
        final rect = Rect.fromLTWH(i * w, rowY(s) + rowH * 0.15, (j - i) * w, rowH * 0.7);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)),
            Paint()..color = Hypnogram.stageColors[s]!);
      }
      i = j;
    }
  }

  @override
  bool shouldRepaint(_HypnoPainter old) => old.stages != stages;
}

/// Barra horizontal con las proporciones de cada fase.
class StageBar extends StatelessWidget {
  const StageBar({super.key, required this.parts});
  final List<(String, double?, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final valid = parts.where((p) => (p.$2 ?? 0) > 0).toList();
    if (valid.isEmpty) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Row(children: [
        for (final p in valid)
          Expanded(
            flex: (p.$2! * 10).round().clamp(1, 1000),
            child: Container(height: 12, color: p.$3),
          ),
      ]),
    );
  }
}

/// Texto suave para estados vacíos.
class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key, this.icon = Icons.info_outline});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Icon(icon, size: 18, color: AppColors.textMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: AppColors.textMuted)),
        ),
      ]),
    );
  }
}

String fmtNum(num? v, {int decimals = 0}) {
  if (v == null) return '—';
  if (decimals == 0) return _thousands(v.round());
  return v.toStringAsFixed(decimals);
}

String _thousands(int v) {
  final s = v.abs().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

String fmtHours(double? h) {
  if (h == null) return '—';
  final total = (h * 60).round();
  return '${total ~/ 60} h ${(total % 60).toString().padLeft(2, '0')} min';
}

const _months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _weekdays = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

String fmtDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
String fmtShortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';
String fmtWeekday(DateTime d) => _weekdays[d.weekday - 1];
String fmtTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
