import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ring/key_store.dart';
import 'ring/ring_service.dart';
import 'src/rust/api/ring.dart';
import 'src/rust/frb_generated.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  runApp(const OuraRingApp());
}

class OuraRingApp extends StatelessWidget {
  const OuraRingApp({super.key});

  @override
  Widget build(BuildContext context) {
    final seed = const Color(0xFF3B6E8F);
    return MaterialApp(
      title: 'Mi anillo',
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true),
      darkTheme: ThemeData(
          colorSchemeSeed: seed, brightness: Brightness.dark, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final keys = KeyStore();
  late final ring = RingService(keys);

  String? serial;
  bool hasKey = false;
  bool busy = false;
  String status = '';
  Map<String, dynamic>? summary;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final k = await keys.keyHex();
    final s = await keys.serial();
    Map<String, dynamic>? data;
    try {
      final raw = await summaryJson(
        dbPath: await ring.dbPath(),
        tzOffsetHours: DateTime.now().timeZoneOffset.inHours,
      );
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['error'] == null) data = decoded;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      hasKey = k != null;
      serial = s;
      summary = data;
    });
  }

  Future<void> _run(String label, Future<String> Function() job) async {
    setState(() {
      busy = true;
      status = label;
    });
    try {
      final msg = await job();
      _snack(msg);
    } catch (e) {
      _snack('Error: $e');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          status = '';
        });
      }
      await _refresh();
    }
  }

  void _setStatus(String s) {
    if (mounted) setState(() => status = s);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pair() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Emparejar el anillo'),
        content: const Text(
          'Solo funciona con un anillo restablecido de fábrica (luz azul '
          'parpadeando en el cargador).\n\n'
          'Después de esto, NO lo configures en la app de Oura: instalaría '
          'su propia clave y esta app perdería el acceso.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Emparejar')),
        ],
      ),
    );
    if (ok != true) return;
    await _run('Emparejando…', () async {
      final r = await ring.pair(onStatus: _setStatus);
      if (r.measurementsError != null) {
        return 'Anillo ${r.pair.serial} emparejado y clave guardada, pero no se '
            'pudieron activar las mediciones. Reinténtalo en Ajustes.';
      }
      return 'Anillo ${r.pair.serial} emparejado. Respalda la clave en Ajustes.';
    });
  }

  Future<void> _sync() => _run('Sincronizando…', () async {
        final r = await ring.sync(
          onStatus: _setStatus,
          onProgress: (p) {
            final kb = (p.bytesLeft.toInt() / 1024).toStringAsFixed(0);
            _setStatus(switch (p.stage) {
              'auth' => 'Autenticando…',
              'setup' => 'Preparando…',
              'time' => 'Ajustando la hora del anillo…',
              'sync' when p.bytesLeft == BigInt.zero && p.eventsSynced > 0 =>
                'Terminando: ${p.eventsSynced} eventos descargados…',
              'sync' => 'Descargando: ${p.eventsSynced} eventos (faltan $kb KB)',
              _ => p.stage,
            });
          },
        );
        return 'Listo: ${r.eventsSynced} eventos leídos, ${r.inserted} nuevos.';
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi anillo'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Ajustes',
            onPressed: busy
                ? null
                : () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => SettingsPage(keys: keys, ring: ring)),
                    );
                    _refresh();
                  },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _RingCard(
              serial: serial,
              hasKey: hasKey,
              busy: busy,
              status: status,
              device: summary?['device'] as Map<String, dynamic>?,
              onPair: _pair,
              onSync: _sync,
            ),
            const SizedBox(height: 16),
            if (summary != null) ...[
              _VitalsCard(summary!),
              const SizedBox(height: 16),
              _NightsCard(summary!),
            ] else if (hasKey)
              const _Hint('Sincroniza para ver tus datos.'),
          ],
        ),
      ),
    );
  }
}

class _RingCard extends StatelessWidget {
  const _RingCard({
    required this.serial,
    required this.hasKey,
    required this.busy,
    required this.status,
    required this.device,
    required this.onPair,
    required this.onSync,
  });

  final String? serial;
  final bool hasKey;
  final bool busy;
  final String status;
  final Map<String, dynamic>? device;
  final VoidCallback onPair;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final battery = device?['battery_pct'];
    final synced = device?['synced'];
    final syncedHm = device?['synced_hm'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(hasKey ? 'Anillo ${serial ?? ''}' : 'Sin anillo emparejado',
                style: t.titleMedium),
            const SizedBox(height: 4),
            if (hasKey)
              Text([
                if (battery != null) 'Batería $battery %',
                if (synced != null) 'Última sincronización $synced $syncedHm',
              ].join(' · '))
            else
              const Text(
                  'Restablece el anillo de fábrica y luego emparéjalo aquí.'),
            const SizedBox(height: 12),
            if (busy) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              Text(status),
            ] else
              Row(children: [
                if (!hasKey)
                  FilledButton.icon(
                      onPressed: onPair,
                      icon: const Icon(Icons.link),
                      label: const Text('Emparejar'))
                else
                  FilledButton.icon(
                      onPressed: onSync,
                      icon: const Icon(Icons.sync),
                      label: const Text('Sincronizar')),
              ]),
          ],
        ),
      ),
    );
  }
}

class _VitalsCard extends StatelessWidget {
  const _VitalsCard(this.summary);
  final Map<String, dynamic> summary;

  @override
  Widget build(BuildContext context) {
    final vitals = (summary['vitals'] as Map?) ?? {};
    final hrv = vitals['hrv'] as Map?;
    final rhr = vitals['rhr'] as Map?;
    final hr = vitals['hr'] as Map?;
    final nights = (summary['nights'] as List?) ?? [];
    final last = nights.isNotEmpty ? nights.last as Map : null;
    final spo2 = last?['spo2_pct'] ?? last?['spo2'];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 24,
          runSpacing: 16,
          children: [
            _Stat('HRV', _num(hrv?['latest']), 'ms', delta: hrv?['delta_pct']),
            _Stat('Pulso en reposo', _num(rhr?['latest']), 'lpm', delta: rhr?['delta_pct']),
            _Stat('Último pulso', _num(hr?['latest']), 'lpm',
                note: hr == null ? null : '${hr['hm']}'),
            _Stat('Temp. piel', _num(last?['skin_temp']), '°C'),
            if (spo2 != null) _Stat('SpO2', _num(spo2), '%'),
          ],
        ),
      ),
    );
  }
}

class _NightsCard extends StatelessWidget {
  const _NightsCard(this.summary);
  final Map<String, dynamic> summary;

  @override
  Widget build(BuildContext context) {
    final nights = ((summary['nights'] as List?) ?? []).reversed.take(14).toList();
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sueño', style: t.titleMedium),
            const SizedBox(height: 8),
            if (nights.isEmpty) const Text('Aún no hay noches registradas.'),
            for (final n in nights.cast<Map>()) _NightRow(n),
          ],
        ),
      ),
    );
  }
}

class _NightRow extends StatelessWidget {
  const _NightRow(this.n);
  final Map n;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final stages = [
      ('Profundo', n['deep_pct'], const Color(0xFF2E4A7D)),
      ('Ligero', n['light_pct'], const Color(0xFF6C9BD2)),
      ('REM', n['rem_pct'], const Color(0xFF9B7FD1)),
      ('Despierto', n['wake_pct'], const Color(0xFFE3A857)),
    ];
    final hasStages = stages.every((s) => s.$2 is num);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${n['date'] ?? ''}  ${n['start'] ?? ''}–${n['end'] ?? ''}',
              style: t.bodyLarge),
          Text([
            if (n['in_bed_h'] != null) '${n['in_bed_h']} h en cama',
            if (n['hrv_ms'] != null) 'HRV ${_num(n['hrv_ms'])} ms',
            if (n['rhr'] != null) 'pulso ${_num(n['rhr'])} lpm',
          ].join(' · '), style: t.bodySmall),
          if (hasStages) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Row(children: [
                for (final s in stages)
                  if ((s.$2 as num) > 0)
                    Expanded(
                      flex: ((s.$2 as num) * 10).round().clamp(1, 1000),
                      child: Tooltip(
                        message: '${s.$1} ${_num(s.$2)} %',
                        child: Container(height: 10, color: s.$3),
                      ),
                    ),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.unit, {this.delta, this.note});
  final String label;
  final String value;
  final String unit;
  final Object? delta;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final d = delta is num ? (delta as num) : null;
    return SizedBox(
      width: 130,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.labelMedium),
          Text.rich(TextSpan(children: [
            TextSpan(text: value, style: t.headlineSmall),
            TextSpan(text: ' $unit', style: t.bodySmall),
          ])),
          if (d != null)
            Text('${d >= 0 ? '+' : ''}${d.toStringAsFixed(0)} % vs. tu media',
                style: t.bodySmall),
          if (note != null) Text(note!, style: t.bodySmall),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(text)));
}

String _num(Object? v) {
  if (v is num) return v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);
  return '—';
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.keys, required this.ring});
  final KeyStore keys;
  final RingService ring;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool busy = false;
  String status = '';

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _copyKey() async {
    final k = await widget.keys.keyHex();
    if (k == null) return _snack('No hay clave guardada.');
    await Clipboard.setData(ClipboardData(text: k));
    _snack('Clave copiada. Guárdala en un lugar seguro (gestor de contraseñas).');
  }

  Future<void> _importKey() async {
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
    await widget.keys.saveKey(k, serialCtrl.text.trim());
    _snack('Clave guardada.');
  }

  Future<void> _enable() async {
    setState(() => busy = true);
    try {
      final lines = await widget.ring.enableMeasurements(
          onStatus: (s) => setState(() => status = s));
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

  Future<void> _export() async {
    try {
      final src = await widget.ring.dbPath();
      final out = '$src.export-${DateTime.now().millisecondsSinceEpoch}.db';
      await exportDatabase(dbPath: src, outPath: out);
      _snack('Copia creada en $out');
    } catch (e) {
      _snack('Error: $e');
    }
  }

  Future<void> _forget() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Olvidar el anillo'),
        content: const Text(
            'Borra la clave de este teléfono. Sin una copia de la clave tendrás '
            'que restablecer el anillo de fábrica para volver a usarlo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Olvidar')),
        ],
      ),
    );
    if (ok == true) {
      await widget.keys.forget();
      _snack('Clave borrada.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(children: [
        if (busy) ...[const LinearProgressIndicator(), ListTile(title: Text(status))],
        ListTile(
          leading: const Icon(Icons.key),
          title: const Text('Copiar clave del anillo'),
          subtitle: const Text('Respáldala: es la única forma de volver a conectar sin restablecer.'),
          onTap: _copyKey,
        ),
        ListTile(
          leading: const Icon(Icons.restore),
          title: const Text('Restaurar clave'),
          subtitle: const Text('Si reinstalas la app y tienes la clave respaldada.'),
          onTap: _importKey,
        ),
        ListTile(
          leading: const Icon(Icons.favorite_outline),
          title: const Text('Activar mediciones de pulso y SpO2'),
          subtitle: const Text('Se activan al emparejar; úsalo si no llegan datos.'),
          enabled: !busy,
          onTap: _enable,
        ),
        ListTile(
          leading: const Icon(Icons.download_outlined),
          title: const Text('Exportar base de datos'),
          subtitle: const Text('Copia SQLite de tus datos, sin la clave.'),
          onTap: _export,
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('Versión del núcleo'),
          subtitle: Text(coreVersion()),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: const Text('Olvidar el anillo'),
          onTap: _forget,
        ),
      ]),
    );
  }
}
