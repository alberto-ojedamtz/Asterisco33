import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../src/rust/api/ring.dart';
import '../ui/theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String status = '';
  bool busy = false;

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.journal.profile;
    final t = Theme.of(context).textTheme;

    Widget header(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
          child: Text(s, style: t.titleSmall?.copyWith(color: AppColors.sleep)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(children: [
        if (busy) ...[const LinearProgressIndicator(), ListTile(title: Text(status))],
        header('Tu perfil'),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: const Text('Sexo, edad y estatura'),
          subtitle: Text('${p.sex == 'F' ? 'Mujer' : 'Hombre'} · ${p.age} años · '
              '${p.heightCm.toStringAsFixed(0)} cm'),
          onTap: () => _editProfile(app),
        ),
        header('Metas'),
        ListTile(
          leading: const Icon(Icons.directions_walk),
          title: const Text('Pasos al día'),
          trailing: Text('${p.stepGoal}'),
          onTap: () => _editInt(app, 'Pasos al día', p.stepGoal, (v) => p.stepGoal = v),
        ),
        ListTile(
          leading: const Icon(Icons.local_fire_department_outlined),
          title: const Text('Calorías activas al día'),
          trailing: Text('${p.activeKcalGoal}'),
          onTap: () => _editInt(
              app, 'Calorías activas', p.activeKcalGoal, (v) => p.activeKcalGoal = v),
        ),
        ListTile(
          leading: const Icon(Icons.bedtime_outlined),
          title: const Text('Horas de sueño'),
          trailing: Text(p.sleepGoalH.toStringAsFixed(1)),
          onTap: () => _editInt(app, 'Minutos de sueño', (p.sleepGoalH * 60).round(),
              (v) => p.sleepGoalH = v / 60),
        ),
        ListTile(
          leading: const Icon(Icons.vaccines_outlined),
          title: const Text('Días entre dosis de Wegovy'),
          trailing: Text('${p.wegovyIntervalDays}'),
          onTap: () => _editInt(app, 'Días entre dosis', p.wegovyIntervalDays,
              (v) => p.wegovyIntervalDays = v.clamp(1, 30)),
        ),
        header('Anillo'),
        ListTile(
          leading: const Icon(Icons.key),
          title: const Text('Copiar clave del anillo'),
          subtitle: const Text('Respáldala: es la única forma de reconectar sin restablecer.'),
          onTap: () async {
            final k = await app.keys.keyHex();
            if (k == null) return _snack('No hay clave guardada.');
            await Clipboard.setData(ClipboardData(text: k));
            _snack('Clave copiada. Guárdala en tu gestor de contraseñas.');
          },
        ),
        ListTile(
          leading: const Icon(Icons.restore),
          title: const Text('Restaurar clave'),
          subtitle: const Text('Si reinstalaste la app y tienes la clave respaldada.'),
          onTap: () => _importKey(app),
        ),
        ListTile(
          leading: const Icon(Icons.favorite_outline),
          title: const Text('Activar mediciones de pulso y SpO2'),
          subtitle: const Text('Úsalo si no llegan datos de pulso.'),
          enabled: !busy,
          onTap: () => _enable(app),
        ),
        ListTile(
          leading: const Icon(Icons.download_outlined),
          title: const Text('Exportar base de datos del anillo'),
          subtitle: const Text('Copia SQLite de tus datos, sin la clave.'),
          onTap: () async {
            try {
              final src = await app.ring.dbPath();
              final out = '$src.export-${DateTime.now().millisecondsSinceEpoch}.db';
              await exportDatabase(dbPath: src, outPath: out);
              _snack('Copia creada en $out');
            } catch (e) {
              _snack('Error: $e');
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('Versión del núcleo'),
          subtitle: Text(coreVersion()),
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: const Text('Olvidar el anillo'),
          onTap: () => _forget(app),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }

  Future<void> _editProfile(AppState app) async {
    final p = app.journal.profile;
    var sex = p.sex;
    final age = TextEditingController(text: '${p.age}');
    final height = TextEditingController(text: p.heightCm.toStringAsFixed(0));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, setSt) {
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Tu perfil', style: Theme.of(c).textTheme.titleLarge),
            const SizedBox(height: 6),
            const Text('Se usa para estimar calorías y tu IMC.',
                style: TextStyle(color: AppColors.textMuted)),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'M', label: Text('Hombre')),
                ButtonSegment(value: 'F', label: Text('Mujer')),
              ],
              selected: {sex},
              onSelectionChanged: (s) => setSt(() => sex = s.first),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: age,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Edad', suffixText: 'años'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: height,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Estatura', suffixText: 'cm'),
                ),
              ),
            ]),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  p.sex = sex;
                  p.age = int.tryParse(age.text)?.clamp(10, 110) ?? p.age;
                  p.heightCm = double.tryParse(height.text)?.clamp(100, 250).toDouble() ?? p.heightCm;
                  await app.updateProfile(p);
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

  Future<void> _editInt(AppState app, String label, int current, void Function(int) set) async {
    final ctrl = TextEditingController(text: '$current');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Guardar')),
        ],
      ),
    );
    final v = int.tryParse(ctrl.text);
    if (ok == true && v != null && v > 0) {
      set(v);
      await app.updateProfile(app.journal.profile);
    }
  }

  Future<void> _importKey(AppState app) async {
    final ctrl = TextEditingController();
    final serialCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Restaurar clave'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: ctrl,
              decoration: const InputDecoration(labelText: 'Clave (32 caracteres hex)')),
          const SizedBox(height: 8),
          TextField(
              controller: serialCtrl,
              decoration: const InputDecoration(labelText: 'Número de serie (opcional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Guardar')),
        ],
      ),
    );
    if (ok != true) return;
    final k = ctrl.text.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(k)) return _snack('La clave no es válida.');
    await app.keys.saveKey(k, serialCtrl.text.trim());
    await app.refresh();
    _snack('Clave guardada.');
  }

  Future<void> _enable(AppState app) async {
    setState(() => busy = true);
    try {
      final lines =
          await app.ring.enableMeasurements(onStatus: (s) => setState(() => status = s));
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Mediciones'),
          content: Text(lines.join('\n')),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
    } catch (e) {
      _snack('Error: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _forget(AppState app) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Olvidar el anillo'),
        content: const Text('Borra la clave de este teléfono. Sin una copia de la clave '
            'tendrás que restablecer el anillo de fábrica para volver a usarlo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Olvidar')),
        ],
      ),
    );
    if (ok == true) {
      await app.keys.forget();
      await app.refresh();
      _snack('Clave borrada.');
    }
  }
}

