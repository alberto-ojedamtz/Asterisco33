import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/app_state.dart';
import '../data/journal.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

const photoViews = ['Frente', 'Lado', 'Espalda'];

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final entries = app.journal.progress.reversed.toList();
    final first = app.journal.progress.isEmpty ? null : app.journal.progress.first;
    final latest = entries.isEmpty ? null : entries.first;
    final t = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        SectionCard(
          title: 'Tu progreso',
          icon: Icons.photo_library_outlined,
          color: AppColors.progress,
          trailing: TextButton.icon(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ProgressEditor())),
            icon: const Icon(Icons.add_a_photo_outlined, size: 18),
            label: const Text('Nuevo'),
          ),
          child: latest == null
              ? const EmptyHint(
                  'Toma fotos de frente, lado y espalda y anota tus medidas. '
                  'Las fotos se quedan solo en tu teléfono.')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (first != null && first != latest) ...[
                    Text('Desde ${fmtDate(first.at)}', style: t.titleSmall),
                    const SizedBox(height: 10),
                    _Compare(first: first, last: latest),
                    const SizedBox(height: 14),
                    _MeasureDiff(first: first, last: latest),
                  ] else
                    const EmptyHint(
                        'Agrega otro registro en unas semanas para comparar el antes y el después.'),
                ]),
        ),
        const SizedBox(height: 12),
        for (final e in entries) ...[
          _EntryCard(entry: e),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.name, this.label, this.height = 160});
  final String? name;
  final String? label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final file = name == null ? null : app.photoFile(name!);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: height,
        color: AppColors.surfaceHigh,
        child: Stack(fit: StackFit.expand, children: [
          if (file != null && file.existsSync())
            GestureDetector(
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => Scaffold(
                            backgroundColor: Colors.black,
                            appBar: AppBar(backgroundColor: Colors.black),
                            body: InteractiveViewer(child: Center(child: Image.file(file))),
                          ))),
              child: Image.file(file, fit: BoxFit.cover, cacheWidth: 600),
            )
          else
            const Icon(Icons.image_not_supported_outlined, color: AppColors.textMuted),
          if (label != null)
            Positioned(
              left: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                child: Text(label!, style: const TextStyle(fontSize: 12)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _Compare extends StatelessWidget {
  const _Compare({required this.first, required this.last});
  final ProgressEntry first;
  final ProgressEntry last;

  @override
  Widget build(BuildContext context) {
    final view = photoViews.firstWhere(
        (v) => first.photos.containsKey(v) && last.photos.containsKey(v),
        orElse: () => '');
    if (view.isEmpty) return const SizedBox.shrink();
    return Row(children: [
      Expanded(child: _Thumb(name: first.photos[view], label: 'Antes · ${fmtShortDate(first.at)}', height: 220)),
      const SizedBox(width: 8),
      Expanded(child: _Thumb(name: last.photos[view], label: 'Ahora · ${fmtShortDate(last.at)}', height: 220)),
    ]);
  }
}

class _MeasureDiff extends StatelessWidget {
  const _MeasureDiff({required this.first, required this.last});
  final ProgressEntry first;
  final ProgressEntry last;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    if (first.weightKg != null && last.weightKg != null) {
      items.add(_diff('Peso', first.weightKg!, last.weightKg!, 'kg'));
    }
    for (final m in measurementNames) {
      final a = first.measurements[m];
      final b = last.measurements[m];
      if (a != null && b != null) items.add(_diff(m, a, b, 'cm'));
    }
    if (items.isEmpty) return const SizedBox.shrink();
    return MetricGrid(items);
  }

  Widget _diff(String name, double a, double b, String unit) {
    final d = b - a;
    return Metric(name, '${d > 0 ? '+' : ''}${d.toStringAsFixed(1)}',
        unit: unit,
        color: d <= 0 ? AppColors.activity : AppColors.heart,
        note: '${b.toStringAsFixed(1)} $unit ahora');
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry});
  final ProgressEntry entry;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: fmtDate(entry.at),
      icon: Icons.event_note_outlined,
      color: AppColors.progress,
      trailing: IconButton(
        icon: const Icon(Icons.delete_outline, size: 20),
        onPressed: () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('¿Borrar este registro?'),
              content: const Text('Se borran también sus fotos del teléfono.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Borrar')),
              ],
            ),
          );
          if (ok == true) await app.remove(app.journal.progress, entry);
        },
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (entry.photos.isNotEmpty)
          Row(children: [
            for (final v in photoViews)
              if (entry.photos.containsKey(v))
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _Thumb(name: entry.photos[v], label: v, height: 140),
                  ),
                ),
          ]),
        if (entry.weightKg != null || entry.measurements.isNotEmpty) ...[
          const SizedBox(height: 12),
          MetricGrid([
            if (entry.weightKg != null)
              Metric('Peso', entry.weightKg!.toStringAsFixed(1), unit: 'kg'),
            for (final m in measurementNames)
              if (entry.measurements[m] != null)
                Metric(m, entry.measurements[m]!.toStringAsFixed(1), unit: 'cm'),
          ]),
        ],
        if (entry.notes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(entry.notes, style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
        ],
      ]),
    );
  }
}

/// Pantalla para crear un registro: fotos, peso y medidas.
class ProgressEditor extends StatefulWidget {
  const ProgressEditor({super.key});

  @override
  State<ProgressEditor> createState() => _ProgressEditorState();
}

class _ProgressEditorState extends State<ProgressEditor> {
  final picker = ImagePicker();
  final photos = <String, XFile>{};
  final ctrls = {for (final m in measurementNames) m: TextEditingController()};
  final weight = TextEditingController();
  final notes = TextEditingController();
  bool saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (weight.text.isEmpty && app.journal.latestWeight != null) {
      weight.text = app.journal.latestWeight!.toStringAsFixed(1);
    }
  }

  Future<void> _pick(String view) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Tomar foto'),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return;
    final f = await picker.pickImage(source: source, maxWidth: 1600, imageQuality: 85);
    if (f != null) setState(() => photos[view] = f);
  }

  double? _parse(String s) => double.tryParse(s.replaceAll(',', '.'));

  Future<void> _save() async {
    final app = AppScope.of(context);
    setState(() => saving = true);
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final saved = <String, String>{};
    for (final e in photos.entries) {
      final ext = e.value.path.split('.').last.toLowerCase();
      final name = '$id-${e.key.toLowerCase()}.${ext.length <= 4 ? ext : 'jpg'}';
      await File(e.value.path).copy(app.photoFile(name).path);
      saved[e.key] = name;
    }
    final measurements = <String, double>{};
    for (final m in measurementNames) {
      final v = _parse(ctrls[m]!.text);
      if (v != null && v > 0) measurements[m] = v;
    }
    await app.addProgress(ProgressEntry(
      id: id,
      at: DateTime.now(),
      photos: saved,
      measurements: measurements,
      weightKg: _parse(weight.text),
      notes: notes.text.trim(),
    ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo registro')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Fotos', style: t.titleMedium),
        const SizedBox(height: 4),
        Text('Usa la misma luz, ropa y distancia cada vez para comparar mejor.',
            style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
        const SizedBox(height: 12),
        Row(children: [
          for (final v in photoViews)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _pick(v),
                  child: Container(
                    height: 150,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.outline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: photos[v] != null
                        ? Image.file(File(photos[v]!.path), fit: BoxFit.cover)
                        : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            const Icon(Icons.add_a_photo_outlined, color: AppColors.progress),
                            const SizedBox(height: 6),
                            Text(v, style: t.labelMedium),
                          ]),
                  ),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 20),
        Text('Medidas', style: t.titleMedium),
        const SizedBox(height: 12),
        _numField(weight, 'Peso', 'kg'),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.6,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          children: [for (final m in measurementNames) _numField(ctrls[m]!, m, 'cm')],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: notes,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'Notas (opcional)'),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: saving ? null : _save,
          icon: saving
              ? const SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.check),
          label: const Text('Guardar registro'),
        ),
      ]),
    );
  }

  Widget _numField(TextEditingController c, String label, String unit) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        decoration: InputDecoration(labelText: label, suffixText: unit),
      );
}
