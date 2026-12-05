import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../ring/key_store.dart';
import '../ring/ring_service.dart';
import '../src/rust/api/ring.dart';
import 'journal.dart';
import 'summary.dart';

/// Estado de toda la app: anillo, resumen calculado y tu bitácora.
class AppState extends ChangeNotifier {
  AppState() : keys = KeyStore() {
    ring = RingService(keys);
  }

  final KeyStore keys;
  late final RingService ring;

  Journal journal = Journal();
  RingSummary? summary;
  String? serial;
  bool hasKey = false;
  bool busy = false;
  String status = '';
  late Directory dataDir;

  File get _journalFile => File('${dataDir.path}${Platform.pathSeparator}journal.json');
  Directory get photosDir => Directory('${dataDir.path}${Platform.pathSeparator}fotos');
  File photoFile(String name) => File('${photosDir.path}${Platform.pathSeparator}$name');

  Future<void> init() async {
    dataDir = File(await ring.dbPath()).parent;
    await photosDir.create(recursive: true);
    journal = await Journal.load(_journalFile);
    await refresh();
  }

  /// Vuelve a leer la clave y a calcular el resumen desde la base del anillo.
  Future<void> refresh() async {
    hasKey = await keys.keyHex() != null;
    serial = await keys.serial();
    try {
      final raw = await summaryJson(
        dbPath: await ring.dbPath(),
        tzOffsetHours: DateTime.now().timeZoneOffset.inHours,
      );
      final decoded = jsonDecode(raw);
      summary = decoded is Map<String, dynamic> && decoded['error'] == null
          ? RingSummary(decoded)
          : null;
    } catch (_) {
      summary = null;
    }
    notifyListeners();
  }

  void _status(String s) {
    status = s;
    notifyListeners();
  }

  /// Ejecuta una tarea larga mostrando el estado; devuelve el mensaje para el usuario.
  Future<String> run(String label, Future<String> Function() job) async {
    if (busy) return 'Espera a que termine la tarea actual.';
    busy = true;
    _status(label);
    try {
      return await job();
    } catch (e) {
      return 'Error: $e';
    } finally {
      busy = false;
      status = '';
      await refresh();
    }
  }

  Future<String> sync() => run('Conectando con el anillo…', () async {
        final r = await ring.sync(
          onStatus: _status,
          onProgress: (p) => _status(switch (p.stage) {
            'auth' => 'Autenticando…',
            'setup' => 'Preparando…',
            'time' => 'Ajustando la hora del anillo…',
            'sync' when p.bytesLeft == BigInt.zero && p.eventsSynced > 0 =>
              'Terminando: ${p.eventsSynced} eventos…',
            'sync' => 'Descargando: ${p.eventsSynced} eventos '
                '(faltan ${(p.bytesLeft.toInt() / 1024).toStringAsFixed(0)} KB)',
            _ => p.stage,
          }),
        );
        return 'Sincronizado: ${r.inserted} datos nuevos.';
      });

  Future<String> pair() => run('Emparejando…', () async {
        final r = await ring.pair(onStatus: _status);
        if (r.measurementsError != null) {
          return 'Anillo ${r.pair.serial} emparejado y clave guardada, pero no se '
              'pudieron activar las mediciones. Reinténtalo en Ajustes.';
        }
        return 'Anillo ${r.pair.serial} emparejado. Respalda la clave en Ajustes.';
      });

  // ── Bitácora ────────────────────────────────────────────────────────────

  Future<void> saveJournal() async {
    await journal.save(_journalFile);
    await _writeCoreProfile();
    notifyListeners();
  }

  /// El núcleo usa sexo, edad, estatura y peso para calcular las calorías.
  /// Se lo pasamos en `profile.json`, junto a la base de datos.
  Future<void> _writeCoreProfile() async {
    final p = journal.profile;
    final file = File('${dataDir.path}${Platform.pathSeparator}profile.json');
    await file.writeAsString(jsonEncode({
      'sex': p.sex,
      'age': p.age,
      'height_m': p.heightCm / 100,
      'weight_kg': journal.latestWeight ?? 75,
    }));
  }

  Future<void> addDose(Dose d) async {
    journal.doses.add(d);
    await saveJournal();
  }

  Future<void> addWeight(WeightEntry w) async {
    journal.weights.add(w);
    await saveJournal();
    await refresh(); // las calorías dependen del peso
  }

  Future<void> addWorkout(Workout w) async {
    journal.workouts.add(w);
    await saveJournal();
  }

  Future<void> addProgress(ProgressEntry e) async {
    journal.progress.add(e);
    if (e.weightKg != null) {
      journal.weights.add(WeightEntry(at: e.at, kg: e.weightKg!));
    }
    await saveJournal();
  }

  Future<void> remove<T>(List<T> list, T item) async {
    list.remove(item);
    if (item is ProgressEntry) {
      for (final name in item.photos.values) {
        try {
          await photoFile(name).delete();
        } catch (_) {}
      }
    }
    await saveJournal();
  }

  Future<void> updateProfile(Profile p) async {
    journal.profile = p;
    await saveJournal();
    await refresh();
  }
}

/// Da acceso a [AppState] desde cualquier pantalla.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
