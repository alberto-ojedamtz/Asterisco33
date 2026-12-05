import 'dart:convert';
import 'dart:io';

/// Datos que escribes tú: Wegovy, peso, entrenamientos, fotos y medidas, perfil.
/// Se guardan en `journal.json` junto a la base de datos del anillo.

class Profile {
  Profile({
    this.sex = 'M',
    this.age = 35,
    this.heightCm = 170,
    this.stepGoal = 8000,
    this.activeKcalGoal = 400,
    this.sleepGoalH = 7.5,
    this.wegovyIntervalDays = 7,
  });

  String sex; // 'M' | 'F'
  int age;
  double heightCm;
  int stepGoal;
  int activeKcalGoal;
  double sleepGoalH;
  int wegovyIntervalDays;

  Map<String, dynamic> toJson() => {
        'sex': sex,
        'age': age,
        'heightCm': heightCm,
        'stepGoal': stepGoal,
        'activeKcalGoal': activeKcalGoal,
        'sleepGoalH': sleepGoalH,
        'wegovyIntervalDays': wegovyIntervalDays,
      };

  static Profile fromJson(Map<String, dynamic> j) => Profile(
        sex: j['sex'] as String? ?? 'M',
        age: (j['age'] as num?)?.toInt() ?? 35,
        heightCm: (j['heightCm'] as num?)?.toDouble() ?? 170,
        stepGoal: (j['stepGoal'] as num?)?.toInt() ?? 8000,
        activeKcalGoal: (j['activeKcalGoal'] as num?)?.toInt() ?? 400,
        sleepGoalH: (j['sleepGoalH'] as num?)?.toDouble() ?? 7.5,
        wegovyIntervalDays: (j['wegovyIntervalDays'] as num?)?.toInt() ?? 7,
      );
}

/// Sitios de inyección, en el orden de rotación sugerido.
const injectionSites = [
  'Abdomen izquierdo',
  'Abdomen derecho',
  'Muslo izquierdo',
  'Muslo derecho',
  'Brazo izquierdo',
  'Brazo derecho',
];

/// Dosis habituales de Wegovy (mg por semana).
const wegovyDoses = [0.25, 0.5, 1.0, 1.7, 2.4];

class Dose {
  Dose({required this.at, required this.mg, required this.site, this.notes = ''});
  final DateTime at;
  final double mg;
  final String site;
  final String notes; // efectos secundarios, apetito…

  Map<String, dynamic> toJson() =>
      {'at': at.toIso8601String(), 'mg': mg, 'site': site, 'notes': notes};
  static Dose fromJson(Map<String, dynamic> j) => Dose(
        at: DateTime.parse(j['at'] as String),
        mg: (j['mg'] as num).toDouble(),
        site: j['site'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
      );
}

class WeightEntry {
  WeightEntry({required this.at, required this.kg});
  final DateTime at;
  final double kg;
  Map<String, dynamic> toJson() => {'at': at.toIso8601String(), 'kg': kg};
  static WeightEntry fromJson(Map<String, dynamic> j) => WeightEntry(
      at: DateTime.parse(j['at'] as String), kg: (j['kg'] as num).toDouble());
}

/// Tipos de ejercicio con su MET aproximado (Compendio de actividades físicas).
const workoutTypes = {
  'Caminar': 3.5,
  'Correr': 9.0,
  'Bicicleta': 7.0,
  'Pesas': 5.0,
  'Natación': 7.0,
  'Yoga': 2.5,
  'HIIT': 8.0,
  'Fútbol': 7.0,
  'Otro': 4.0,
};

class Workout {
  Workout({required this.at, required this.type, required this.minutes, required this.kcal});
  final DateTime at;
  final String type;
  final int minutes;
  final int kcal;
  Map<String, dynamic> toJson() =>
      {'at': at.toIso8601String(), 'type': type, 'minutes': minutes, 'kcal': kcal};
  static Workout fromJson(Map<String, dynamic> j) => Workout(
        at: DateTime.parse(j['at'] as String),
        type: j['type'] as String,
        minutes: (j['minutes'] as num).toInt(),
        kcal: (j['kcal'] as num).toInt(),
      );
}

/// Medidas corporales en centímetros.
const measurementNames = ['Cuello', 'Pecho', 'Cintura', 'Cadera', 'Brazo', 'Muslo'];

class ProgressEntry {
  ProgressEntry({
    required this.id,
    required this.at,
    required this.photos,
    required this.measurements,
    this.weightKg,
    this.notes = '',
  });
  final String id;
  final DateTime at;
  /// Vista → nombre del archivo en la carpeta de fotos ('Frente', 'Lado', 'Espalda').
  final Map<String, String> photos;
  final Map<String, double> measurements;
  final double? weightKg;
  final String notes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'at': at.toIso8601String(),
        'photos': photos,
        'measurements': measurements,
        'weightKg': weightKg,
        'notes': notes,
      };
  static ProgressEntry fromJson(Map<String, dynamic> j) => ProgressEntry(
        id: j['id'] as String,
        at: DateTime.parse(j['at'] as String),
        photos: Map<String, String>.from(j['photos'] as Map? ?? {}),
        measurements: (j['measurements'] as Map? ?? {})
            .map((k, v) => MapEntry(k as String, (v as num).toDouble())),
        weightKg: (j['weightKg'] as num?)?.toDouble(),
        notes: j['notes'] as String? ?? '',
      );
}

class Journal {
  Journal({
    Profile? profile,
    List<Dose>? doses,
    List<WeightEntry>? weights,
    List<Workout>? workouts,
    List<ProgressEntry>? progress,
  })  : profile = profile ?? Profile(),
        doses = doses ?? [],
        weights = weights ?? [],
        workouts = workouts ?? [],
        progress = progress ?? [];

  Profile profile;
  final List<Dose> doses;
  final List<WeightEntry> weights;
  final List<Workout> workouts;
  final List<ProgressEntry> progress;

  void sortAll() {
    doses.sort((a, b) => a.at.compareTo(b.at));
    weights.sort((a, b) => a.at.compareTo(b.at));
    workouts.sort((a, b) => a.at.compareTo(b.at));
    progress.sort((a, b) => a.at.compareTo(b.at));
  }

  double? get latestWeight => weights.isEmpty ? null : weights.last.kg;

  Dose? get lastDose => doses.isEmpty ? null : doses.last;

  DateTime? get nextDoseAt =>
      lastDose?.at.add(Duration(days: profile.wegovyIntervalDays));

  /// Siguiente sitio en la rotación después del último usado.
  String get suggestedSite {
    final last = lastDose?.site;
    final i = injectionSites.indexOf(last ?? '');
    return injectionSites[(i + 1) % injectionSites.length];
  }

  double? get bmi {
    final w = latestWeight;
    final h = profile.heightCm / 100;
    if (w == null || h <= 0) return null;
    return w / (h * h);
  }

  Map<String, dynamic> toJson() => {
        'version': 1,
        'profile': profile.toJson(),
        'doses': doses.map((e) => e.toJson()).toList(),
        'weights': weights.map((e) => e.toJson()).toList(),
        'workouts': workouts.map((e) => e.toJson()).toList(),
        'progress': progress.map((e) => e.toJson()).toList(),
      };

  static Journal fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) =>
        ((j[key] as List?) ?? []).map((e) => f(Map<String, dynamic>.from(e as Map))).toList();
    return Journal(
      profile: Profile.fromJson(Map<String, dynamic>.from(j['profile'] as Map? ?? {})),
      doses: list('doses', Dose.fromJson),
      weights: list('weights', WeightEntry.fromJson),
      workouts: list('workouts', Workout.fromJson),
      progress: list('progress', ProgressEntry.fromJson),
    )..sortAll();
  }

  static Future<Journal> load(File file) async {
    try {
      if (await file.exists()) {
        return Journal.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
      }
    } catch (_) {
      // Si el archivo está dañado, conserva una copia y empieza de cero.
      try {
        await file.copy('${file.path}.danado-${DateTime.now().millisecondsSinceEpoch}');
      } catch (_) {}
    }
    return Journal();
  }

  Future<void> save(File file) async {
    sortAll();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(const JsonEncoder.withIndent(' ').convert(toJson()));
    await tmp.rename(file.path);
  }
}
